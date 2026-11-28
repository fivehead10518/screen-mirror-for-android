# Android Screen Mirror
# Startet scrcpy ohne Konsole, findet das Android-Gerät selbst (USB, WLAN, neue IP) und öffnet ein
# Fenster in fester Größe ohne schwarze Ränder, mittig im rechten Drittel des Hauptbildschirms.
#
# Gerätesuche:
#   - Erster Start: alle erreichbaren Geräte (USB, bestehende WLAN-Verbindungen, Kabelloses Debugging,
#     Heimnetz) einsammeln; bei mehreren fragt ein Aufgabendialog. Das Gerät wird gemerkt (Seriennummer).
#   - Danach: bestehende Verbindung -> zuletzt bekannte IP -> USB (WLAN-Modus einschalten)
#     -> Kabelloses Debugging -> neue IP im Heimnetz.
# Einstellungen: %APPDATA%\AndroidScreenMirror\device.json  (löschen = anderes Gerät verwenden)
# Dialoge: Windows-Aufgabendialog aus AndroidScreenMirror.Native.dll (gemeinsamer Kern, siehe source\shared).

$ErrorActionPreference = 'Continue'
$dir      = Split-Path -Parent $MyInvocation.MyCommand.Path
$adb      = Join-Path $dir 'adb.exe'
$appId    = 'AndroidScreenMirror'      # gleiche ID wie die Startmenü-Verknüpfung -> ein Taskleisten-Symbol
$appName  = 'Android Screen Mirror'
$launcher = Join-Path $dir 'AndroidScreenMirror.exe'
$dataDir  = Join-Path $env:APPDATA $appId
$cfgFile  = Join-Path $dataDir 'device.json'
$port     = 5555

Add-Type -Path (Join-Path $dir 'AndroidScreenMirror.Native.dll')
[WinNative.TaskDialog]::IconSource = $launcher
[WinNative.VisualStyles]::ManifestSource = $launcher
function T([string]$de, [string]$en) { [WinNative.Lang]::T($de, $en) }

# In echten Bildschirmpixeln rechnen (wie scrcpy), sonst stimmen Position und Dialoge bei Skalierung nicht
[WinNative.Win]::SetThreadDpiAwarenessContext([IntPtr](-4)) | Out-Null   # PER_MONITOR_AWARE_V2

# ---------------------------------------------------------------- Nur einmal starten
$mutex = New-Object System.Threading.Mutex($false, "Local\$appId")
$first = $true
try { $first = $mutex.WaitOne(0) } catch { $first = $true }   # verwaister Mutex nach Absturz = frei
if (-not $first) {
    # Läuft schon: vorhandenes Fenster nach vorne holen
    $own = Get-CimInstance Win32_Process -Filter "Name='scrcpy.exe'" |
        Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($dir + '\', 'OrdinalIgnoreCase') }
    foreach ($o in $own) {
        $h = [WinNative.Win]::FindWindowOfProcess([int]$o.ProcessId, 'SDL_app')
        if ($h -ne [IntPtr]::Zero) { [WinNative.Win]::BringToFront($h); break }
    }
    exit
}

# ---------------------------------------------------------------- Einstellungen
function Read-Config {
    if (Test-Path $cfgFile) { try { return Get-Content $cfgFile -Raw | ConvertFrom-Json } catch { } }
    return [pscustomobject]@{ serial = $null; ip = $null }
}
function Save-Config($serial, $ip) {
    New-Item -ItemType Directory -Force $dataDir | Out-Null
    [pscustomobject]@{ serial = $serial; ip = $ip } | ConvertTo-Json | Set-Content $cfgFile -Encoding UTF8
}
$cfg = Read-Config

# ---------------------------------------------------------------- adb-Hilfsfunktionen
function Invoke-Adb { & $adb @args 2>&1 | ForEach-Object { "$_" } }

function Get-DeviceSerial([string]$target) {
    $s = Invoke-Adb -s $target shell getprop ro.serialno | Select-Object -First 1
    if ($s) { return $s.Trim() } else { return $null }
}

# Passt das Gerät hinter $target? (Ohne gemerkte Seriennummer passt jedes Gerät.)
function Test-Device([string]$target) {
    $s = Get-DeviceSerial $target
    if (-not $s -or $s -match 'error|not found|offline|unauthorized') { return $null }
    if ($cfg.serial -and $s -ne $cfg.serial) { return $null }
    return $s
}

function Get-DeviceModel([string]$target) {
    $m = Invoke-Adb -s $target shell getprop ro.product.model | Select-Object -First 1
    if ($m) { return $m.Trim() } else { return $target }
}

function Test-Port([string]$target, [int]$timeoutMs = 700) {
    # Schnelltest, ob ip:port antwortet (adb connect wartet sonst bis zu 20 s)
    $ip, $p = $target -split ':'
    $c = New-Object System.Net.Sockets.TcpClient
    try { $t = $c.ConnectAsync($ip, [int]$p); return ($t.Wait($timeoutMs) -and $c.Connected) }
    catch { return $false } finally { $c.Close() }
}

function Connect-Device([string]$target) {
    if (-not (Test-Port $target)) { return $null }
    $out = (Invoke-Adb connect $target) -join ' '
    if ($out -match 'connected to') {
        Start-Sleep -Milliseconds 300
        $s = Test-Device $target
        if ($s) { return $s }
    }
    # Nur Verbindungen trennen, die wir selbst gerade aufgebaut haben (andere Programme nicht stören)
    if ($out -notmatch 'already connected') { Invoke-Adb disconnect $target | Out-Null }
    return $null
}

function Get-AdbDevices {
    Invoke-Adb devices | Where-Object { $_ -match '^(\S+)\s+device$' } | ForEach-Object {
        [pscustomobject]@{ Id = $Matches[1]; Network = ($Matches[1] -match ':\d+$') }
    }
}

# Adressen von Geräten im Netz: Kabelloses Debugging (mDNS) und offener adb-Port im eigenen /24-Netz
function Get-NetworkTargets {
    $targets = New-Object System.Collections.Generic.List[string]
    foreach ($line in (Invoke-Adb mdns services | Where-Object { $_ -match '_adb-tls-connect' })) {
        if ($line -match '(\d+\.\d+\.\d+\.\d+:\d+)') { $targets.Add($Matches[1]) }
    }
    $myIps = [System.Net.Dns]::GetHostAddresses([System.Net.Dns]::GetHostName()) | Where-Object {
        $_.AddressFamily -eq 'InterNetwork' -and -not $_.ToString().StartsWith('169.254.') -and $_.ToString() -ne '127.0.0.1'
    }
    foreach ($my in $myIps) {
        $prefix = ($my.ToString() -split '\.')[0..2] -join '.'
        $probes = foreach ($n in 1..254) {
            $c = New-Object System.Net.Sockets.TcpClient
            [pscustomobject]@{ Ip = "$prefix.$n"; Client = $c; Task = $c.ConnectAsync("$prefix.$n", $port) }
        }
        Start-Sleep -Milliseconds 1500
        $probes | Where-Object { $_.Task.Status -eq 'RanToCompletion' } | ForEach-Object { $targets.Add("$($_.Ip):$port") }
        $probes | ForEach-Object { $_.Client.Close() }
    }
    return $targets
}

# Auswahl per Aufgabendialog, wenn beim ersten Start mehrere Geräte erreichbar sind
function Select-Device($list) {
    $page = New-Object WinNative.TaskDialogPage
    $page.Title = $appName
    $page.Icon = [WinNative.TaskDialogIcon]::App
    $page.Instruction = T 'Welches Gerät soll gespiegelt werden?' 'Which device do you want to mirror?'
    $page.Content = T 'Ihre Auswahl wird gemerkt. Ein anderes Gerät können Sie später wählen, indem Sie die App neu installieren und dabei die Einstellungen löschen.' `
                      'Your choice will be remembered. To choose a different device later, reinstall the app and delete the settings while uninstalling.'
    for ($i = 0; $i -lt $list.Count; $i++) {
        $kind = if ($list[$i].Network) { T 'WLAN' 'Wi-Fi' } else { 'USB' }
        $page.RadioButtons.Add([WinNative.TaskDialogButton]::new(1000 + $i, "$($list[$i].Model)  ($kind)"))
    }
    $page.CommonButtons = [WinNative.TaskDialogButtons]::OK -bor [WinNative.TaskDialogButtons]::Cancel
    $r = [WinNative.TaskDialog]::Show($page)
    if ($r -ne [WinNative.TaskDialogButtons]::IdOK) { return $null }
    return $list[$page.SelectedRadio - 1000]
}

# USB-Gerät auf WLAN umstellen und per WLAN verbinden (sonst per USB weiter)
function Use-UsbDevice($d) {
    $ipLine = Invoke-Adb -s $d.Id shell ip -f inet addr show wlan0
    if (($ipLine -join ' ') -match 'inet (\d+\.\d+\.\d+\.\d+)/') {
        $ip = $Matches[1]
        Invoke-Adb -s $d.Id tcpip $port | Out-Null
        Start-Sleep -Seconds 2
        for ($i = 0; $i -lt 5; $i++) {
            $s = Connect-Device "${ip}:$port"; if ($s) { return @("${ip}:$port", $s) }
            Start-Sleep -Seconds 1
        }
    }
    return @($d.Id, $d.Serial)
}

function Find-Device {
    Invoke-Adb start-server | Out-Null

    # Bereits verbundene Geräte (WLAN und USB); mit gemerkter Seriennummer nur dieses Gerät
    $connected = @(Get-AdbDevices | ForEach-Object {
        $s = Test-Device $_.Id
        if ($s) { [pscustomobject]@{ Id = $_.Id; Network = $_.Network; Serial = $s; Model = (Get-DeviceModel $_.Id); Ours = $false } }
    })

    if (-not $cfg.serial) {
        # Erster Start: alle erreichbaren Geräte einsammeln und bei mehreren fragen
        $all = New-Object System.Collections.ArrayList; $connected | ForEach-Object { [void]$all.Add($_) }
        foreach ($t in (Get-NetworkTargets)) {
            if ($all | Where-Object { $_.Id -eq $t }) { continue }
            $s = Connect-Device $t
            if ($s) { [void]$all.Add([pscustomobject]@{ Id = $t; Network = $true; Serial = $s; Model = (Get-DeviceModel $t); Ours = $true }) }
        }
        if ($all.Count -eq 0) { return $null }
        $unique = @($all | Sort-Object { -not $_.Network } | Group-Object Serial | ForEach-Object { $_.Group[0] })
        # Immer bestätigen lassen (auch bei nur einem Gerät): es könnte z. B. das Gerät eines anderen Programms sein
        $script:busy.Stop(); $chosen = Select-Device $unique
        # Selbst aufgebaute Verbindungen zu nicht gewählten Geräten wieder trennen
        $all | Where-Object { $_.Ours -and (-not $chosen -or $_.Serial -ne $chosen.Serial) } | ForEach-Object { Invoke-Adb disconnect $_.Id | Out-Null }
        if (-not $chosen) { exit }
        $cfg.serial = $chosen.Serial
        $connected = @($all | Where-Object { $_.Serial -eq $chosen.Serial })
    }

    # 1. Per WLAN verbunden?
    $net = $connected | Where-Object Network | Select-Object -First 1
    if ($net) { return @($net.Id, $net.Serial) }

    # 2. Zuletzt bekannte IP
    if ($cfg.ip) {
        $s = Connect-Device "$($cfg.ip):$port"; if ($s) { return @("$($cfg.ip):$port", $s) }
    }

    # 3. Per USB angeschlossen? -> WLAN-Modus einschalten und per WLAN verbinden
    $usb = $connected | Where-Object { -not $_.Network } | Select-Object -First 1
    if ($usb) { return (Use-UsbDevice $usb) }

    # 4./5. Kabelloses Debugging oder neue IP im Heimnetz
    foreach ($t in (Get-NetworkTargets)) {
        $s = Connect-Device $t; if ($s) { return @($t, $s) }
    }
    return $null
}

# ---------------------------------------------------------------- Gerät suchen
while ($true) {
    # Suchanzeige erscheint nur, wenn die Suche länger als 1,5 s dauert
    $busy = [WinNative.BusyDialog]::Start($appName, (T 'Android-Gerät wird gesucht …' 'Looking for your Android device …'),
        (T 'Das dauert normalerweise nur wenige Sekunden.' 'This usually takes just a few seconds.'), 1500)
    $found = Find-Device
    $busy.Stop()
    if ($busy.Cancelled) { exit }
    if ($found) { break }

    $page = New-Object WinNative.TaskDialogPage
    $page.Title = $appName
    $page.Icon = [WinNative.TaskDialogIcon]::Warning
    $page.Instruction = T 'Kein Android-Gerät gefunden' 'No Android device found'
    # Hinweis: Texte mit „…“ in einfachen Anführungszeichen (PowerShell 5.1 wertet „ und “ sonst als Stringende)
    $nl = [Environment]::NewLine
    $page.Content = T ('• Ist „USB-Debugging“ in den Entwickleroptionen eingeschaltet?' + $nl +
                       '• Ist das Gerät im selben WLAN wie dieser PC?' + $nl +
                       '• Beim ersten Start und nach einem Neustart des Geräts: Schließen Sie es einmal per USB-Kabel an.') `
                      ('• Is "USB debugging" turned on in Developer options?' + $nl +
                       '• Is the device on the same Wi-Fi network as this PC?' + $nl +
                       '• On first start and after restarting the device: connect it once with a USB cable.')
    $page.Buttons.Add([WinNative.TaskDialogButton]::new(200, (T 'Erneut suchen' 'Search again')))
    $page.CommonButtons = [WinNative.TaskDialogButtons]::Close
    $page.DefaultButton = 200
    if ([WinNative.TaskDialog]::Show($page) -ne 200) { exit }
}
$target, $serial = $found
$ip = if ($target -match '^(\d+\.\d+\.\d+\.\d+):') { $Matches[1] } else { $cfg.ip }
Save-Config $serial $ip

# Bildschirmgröße des Geräts (für das exakte Seitenverhältnis)
$devW = 0; $devH = 0
$size = Invoke-Adb -s $target shell wm size
$line = ($size | Where-Object { $_ -match 'Override size' } | Select-Object -First 1)
if (-not $line) { $line = ($size | Where-Object { $_ -match 'Physical size' } | Select-Object -First 1) }
if ($line -match '(\d+)x(\d+)') { $devW = [int]$Matches[1]; $devH = [int]$Matches[2] }
if ($devW -le 0 -or $devH -le 0) { $devW = 9; $devH = 20 }

# ---------------------------------------------------------------- Größe und Position
# Größtes ganzzahliges Vielfaches des gekürzten Seitenverhältnisses, das auf den Bildschirm passt
# (max. 80 % der Höhe, max. 1/3 der Breite) -> Bild ohne schwarze Ränder.
$dpi = [uint32]96
$wa  = [WinNative.Win]::PrimaryWorkArea([ref]$dpi)
$waW = $wa.R - $wa.L; $waH = $wa.B - $wa.T
$frame = New-Object WinNative.Win+RECT
[WinNative.Win]::AdjustWindowRectExForDpi([ref]$frame, 0x00CE0000, $false, 0, $dpi) | Out-Null   # Titelleiste + Rand (mit Ziehrahmen, ohne Maximieren)
$frameTop = -$frame.T; $frameH = $frame.B - $frame.T
$margin = [int](16 * $dpi / 96)
$maxH = [math]::Min([int]($waH * 0.8), $waH - $frameH - 2 * $margin)
$maxW = [math]::Max([int]($waW / 3) - 2 * $margin, [int]($waW * 0.25))

function Get-Gcd([int]$a, [int]$b) { while ($b -ne 0) { $t = $b; $b = $a % $b; $a = $t }; return $a }
$g = Get-Gcd $devW $devH
$bw = $devW / $g; $bh = $devH / $g
$k = [math]::Min([math]::Floor($maxH / $bh), [math]::Floor($maxW / $bw))
if ($k -ge 1) {
    $imgW = [int]($bw * $k); $imgH = [int]($bh * $k)
} else {
    $scale = [math]::Min($maxH / $devH, $maxW / $devW)
    $imgW = [int][math]::Round($devW * $scale); $imgH = [int][math]::Round($devH * $scale)
}
$third = [int]($waW / 3)
$posX  = $wa.L + $waW - $third + [int](($third - $imgW) / 2)
if ($posX + $imgW + $margin -gt $wa.R) { $posX = $wa.R - $margin - $imgW }
$posY  = $wa.T + [int](($waH - $imgH - $frameH) / 2) + $frameTop

$options = @("--serial=$target", "--window-width=$imgW", "--window-height=$imgH", "--window-x=$posX", "--window-y=$posY")
$p = Start-Process -FilePath (Join-Path $dir 'scrcpy.exe') -ArgumentList $options -WorkingDirectory $dir -NoNewWindow -PassThru

# ---------------------------------------------------------------- Fenster einrichten
$h = [IntPtr]::Zero
for ($i = 0; $i -lt 300 -and -not $p.HasExited; $i++) {
    $h = [WinNative.Win]::FindWindowOfProcess($p.Id, 'SDL_app')
    if ($h -ne [IntPtr]::Zero) {
        $c = New-Object WinNative.Win+RECT; [WinNative.Win]::GetClientRect($h, [ref]$c) | Out-Null
        if ($c.R -gt 0 -and $c.B -gt 0) { break }
    }
    Start-Sleep -Milliseconds 100
}
if ($p.HasExited -or $h -eq [IntPtr]::Zero) { exit }

try { [WinNative.AppModel]::SetWindow($h, $appId, "`"$launcher`"", $appName, "$launcher,0") } catch { }

# Titelleiste passend zum Windows-Farbmodus (hell/dunkel)
$dark = [WinNative.Win]::AppsUseDarkMode()
[WinNative.Win]::SetDarkTitleBar($h, $dark)

# Nur den Maximieren-Knopf entfernen. Der Ziehrahmen bleibt, damit die Titelleiste die reguläre Windows-Höhe
# behält (Fenster ohne Ziehrahmen bekommen die schmalere Dialog-Titelleiste). Größe und Bild bleiben unverändert.
$GWL_STYLE = -16; $WS_MAXIMIZEBOX = 0x00010000
$style = [WinNative.Win]::GetWindowLong($h, $GWL_STYLE) -band (-bnot $WS_MAXIMIZEBOX)
[WinNative.Win]::SetWindowLong($h, $GWL_STYLE, $style) | Out-Null
# SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE|SWP_FRAMECHANGED
[WinNative.Win]::SetWindowPos($h, [IntPtr]::Zero, 0, 0, 0, 0, 0x0001 -bor 0x0002 -bor 0x0004 -bor 0x0010 -bor 0x0020) | Out-Null

# Feste Größe: Ziehen am Rand, Andocken und Maximieren werden sofort zurückgesetzt, Verschieben bleibt möglich
$sizeLock = [WinNative.SizeLock]::Start($h, $p.Id)
# Solange scrcpy läuft: bei Wechsel hell/dunkel die Titelleiste nachziehen
while (-not $p.HasExited) {
    Start-Sleep -Seconds 2
    $now = [WinNative.Win]::AppsUseDarkMode()
    if ($now -ne $dark) {
        $dark = $now
        [WinNative.Win]::SetDarkTitleBar($h, $dark)
        [WinNative.Win]::SetWindowPos($h, [IntPtr]::Zero, 0, 0, 0, 0, 0x0001 -bor 0x0002 -bor 0x0004 -bor 0x0010 -bor 0x0020) | Out-Null
    }
}
$mutex.ReleaseMutex()
