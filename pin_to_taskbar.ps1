# Lag snarvei og pin til oppgavelinjen
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$vbsPath = Join-Path $scriptDir "start.vbs"
$shortcutPath = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Skjermlys.lnk"

$wsh = New-Object -ComObject WScript.Shell
$shortcut = $wsh.CreateShortcut($shortcutPath)
$shortcut.TargetPath = "wscript.exe"
$shortcut.Arguments = "`"$vbsPath`""
$shortcut.WorkingDirectory = $scriptDir
$shortcut.WindowStyle = 1
$shortcut.Description = "Demp skjermen til 2%"
$shortcut.Save()

Write-Host "Snarvei opprettet: $shortcutPath"

# Pin til oppgavelinjen via Shell verb
$shell = New-Object -ComObject Shell.Application
$folder = $shell.Namespace((Split-Path $shortcutPath))
$item = $folder.ParseName((Split-Path $shortcutPath -Leaf))

$verbs = $item.Verbs()
foreach ($verb in $verbs) {
    if ($verb.Name -match "oppgavelinje|taskbar|pin") {
        $verb.DoIt()
        Write-Host "Pinnet til oppgavelinjen!"
        break
    }
}
Write-Host "Ferdig. Hvis ikke pinnet automatisk, hoyre-klikk 'Skjermlys' i Start-menyen og velg 'Fest til oppgavelinjen'."
