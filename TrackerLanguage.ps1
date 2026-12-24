# Lingua del tracker e del launcher: 'it' o 'en', scelta nelle loro finestre e salvata in language.txt; italiano se manca.
# Un file a sé e non settings.json: il launcher riscrive settings.json con la sua copia e cancellerebbe la scelta fatta nel tracker.
# Le variabili sono globali perché i pannelli le usano dentro closure (GetNewClosure), che non vedono quelle dello script.

$global:TrackerLanguagePath = Join-Path $env:LOCALAPPDATA 'KaizoIronmonRunDesk\language.txt'
$global:TrackerLanguage = 'it'
if ([IO.File]::Exists($global:TrackerLanguagePath) -and ([IO.File]::ReadAllText($global:TrackerLanguagePath).Trim() -eq 'en')) { $global:TrackerLanguage = 'en' }

# Il testo nella lingua scelta.
function L([string]$It, [string]$En) { if ($global:TrackerLanguage -eq 'en') { return $En } return $It }

function Save-TrackerLanguage([ValidateSet('it', 'en')][string]$Language) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $global:TrackerLanguagePath) | Out-Null
    [IO.File]::WriteAllText($global:TrackerLanguagePath, $Language)
}

# Scelta della lingua in una finestra: si salva e si riapre lo script, così ogni testo (anche quelli già scritti) cambia.
function New-TrackerLanguageBox([string]$ScriptPath, [System.Windows.Window]$Window) {
    $box = [System.Windows.Controls.ComboBox]::new()
    $box.Width = 92
    $box.VerticalAlignment = 'Center'
    $box.ToolTip = L 'Lingua del tracker' 'Tracker language'
    [void]$box.Items.Add('Italiano'); [void]$box.Items.Add('English')
    $box.SelectedIndex = if ($global:TrackerLanguage -eq 'en') { 1 } else { 0 }
    $box.Add_SelectionChanged(({
        $language = if ($box.SelectedIndex -eq 1) { 'en' } else { 'it' }
        if ($language -eq $global:TrackerLanguage) { return }
        Save-TrackerLanguage $language
        Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $ScriptPath + '"')) -WindowStyle Hidden   # se no accanto al tracker si apre una finestra nera del terminale
        $Window.Close()
    }).GetNewClosure())
    return $box
}

# Testi fissi di uno XAML: chi compare in $Texts (testo del file -> @(italiano, inglese)) prende quello della lingua scelta.
function Convert-TrackerXaml([xml]$Xaml, [hashtable]$Texts) {
    foreach ($attribute in 'Text', 'Content', 'ToolTip', 'Title', 'Header') {
        foreach ($node in @($Xaml.SelectNodes("//*[@$attribute]"))) {
            $pair = $Texts[[string]$node.GetAttribute($attribute)]
            if ($pair) { $node.SetAttribute($attribute, (L $pair[0] $pair[1])) }
        }
    }
}

# Nomi e descrizioni ufficiali italiane (TrackerItalianData.ps1); in inglese, o se manca la traduzione, restano quelli della ROM.
# Caricati sempre (meno di 0,1 s): così la lingua si può cambiare anche dopo, come fanno le prove.
. (Join-Path $PSScriptRoot 'TrackerItalianData.ps1')
function Get-TrackerItalian([hashtable]$Table, [string]$Key) { if ($global:TrackerLanguage -eq 'it') { return $Table[$Key] } }

function ConvertTo-TrackerNameKey([string]$Name) { return ($Name -replace '[^A-Za-z0-9]', '').ToUpperInvariant() }

# Un nome della ROM tutto in maiuscolo (TACKLE) resta in maiuscolo anche tradotto (AZIONE).
function Get-TrackerTranslatedName([hashtable]$Table, [string]$Name) {
    $italian = Get-TrackerItalian $Table (ConvertTo-TrackerNameKey $Name)
    if (-not $italian) { return $Name }
    if ($Name -cmatch '[a-z]') { return $italian }
    return $italian.ToUpper()
}
function Get-TrackerMoveName([string]$Name) { return Get-TrackerTranslatedName $global:italianMoveNames $Name }
function Get-TrackerAbilityName([string]$Name) { return Get-TrackerTranslatedName $global:italianAbilityNames $Name }
function Get-TrackerItemName([string]$Name) { return Get-TrackerTranslatedName $global:italianItemNames $Name }
function Get-TrackerMoveDescription([string]$Name, [string]$RomText) {
    $italian = Get-TrackerItalian $global:italianMoveDescriptions (ConvertTo-TrackerNameKey $Name)
    if ($italian) { return $italian }
    return $RomText
}
function Get-TrackerAbilityDescription([string]$Name, [string]$RomText) {
    $italian = Get-TrackerItalian $global:italianAbilityDescriptions (ConvertTo-TrackerNameKey $Name)
    if ($italian) { return $italian }
    return $RomText
}
# Tipi: il codice li usa in inglese (Fire, Water...); solo il testo a schermo si traduce.
function Get-TrackerTypeName([string]$Type) {
    $italian = Get-TrackerItalian $global:italianTypeNames $Type
    if ($italian) { return $italian }
    return $Type
}
function Get-TrackerNatureName([int]$Index, [string]$English) {
    if ($global:TrackerLanguage -eq 'it' -and $Index -ge 0 -and $Index -lt $global:italianNatureNames.Count) { return $global:italianNatureNames[$Index] }
    return $English
}
