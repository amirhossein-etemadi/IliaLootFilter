#Requires -Version 5.1
<#
.SYNOPSIS
    Path of Exile 2 — Economy-Based Loot Filter Generator

.DESCRIPTION
    Fetches live item prices from poe2scout.com and writes a valid .filter
    file for Path of Exile 2.  Run via RunFilter.bat (double-click) or
    directly with:  powershell -ExecutionPolicy Bypass -File poe2-filter-gen.ps1

.NOTES
    PowerShell 5.1 only.  No external modules required.
    Cache files are stored in .\poe2filter_cache\ next to this script.
#>

# ============================================================================
# CONFIGURATION — Tune tiers, visuals, and floors here without touching logic
# ============================================================================

# --- API ---
$CFG_API_BASE       = "https://api.poe2scout.com"
$CFG_API_REALM      = "poe2"
$CFG_API_USERAGENT  = "PoE2-FilterGen/1.0"
$CFG_CACHE_DIR      = Join-Path $PSScriptRoot "poe2filter_cache"
$CFG_CACHE_TTL_MIN  = 30      # minutes before a cached response is re-fetched

# --- Tier Thresholds (all expressed as a fraction of one Divine Orb) ---
#   The script fetches the live Divine price each run, so these ratios
#   auto-adjust as the economy shifts — never edit for a new div:exalt ratio.
$CFG_T0_MIN = 1.00   # Jackpot  : frac >= 1.0 div
$CFG_T1_MIN = 0.25   # High     : 0.25 <= frac < 1.0
$CFG_T2_MIN = 0.05   # Beam     : 0.05 <= frac < 0.25  (beams start here)
$CFG_T3_MIN = 0.01   # Colored  : 0.01 <= frac < 0.05
                     # T4 Plain : floor <= frac < 0.01
                     # Hidden   : frac < floor

# --- Per-Context Hide Floors ---
$CFG_FLOOR_EARLY    = 0.002   # Early Game    : show nearly all priced currency
$CFG_FLOOR_ENDGAME  = 0.02    # Early Endgame : drop trivial leveling orbs
$CFG_FLOOR_UBER     = 0.10    # Uber Endgame  : maximum clutter culling

# --- T0 Jackpot — identical in all three contexts (always fires) ---
$CFG_T0_FONT   = 45
$CFG_T0_TEXT   = "255 255 255 255"    # white text
$CFG_T0_BG     = "20 10 0 255"        # near-black background
$CFG_T0_BORDER = "255 200 0 255"      # gold border
$CFG_T0_SOUND  = "PlayAlertSound 6 300"
$CFG_T0_ICON   = "MinimapIcon 0 Yellow Star"
$CFG_T0_BEAM   = "PlayEffect White"   # permanent beam

# --- T1 High Value ---
$CFG_T1_FONT   = 40
$CFG_T1_TEXT   = "255 215 0 255"      # gold text
$CFG_T1_BG     = "30 20 0 210"        # dark amber background
$CFG_T1_BORDER = "255 140 0 255"      # orange border
$CFG_T1_SOUND  = "PlayAlertSound 2 250"
$CFG_T1_ICON   = "MinimapIcon 1 Yellow Circle"
$CFG_T1_BEAM   = "PlayEffect Yellow Temp"

# --- T2 Worth a Beam ---
$CFG_T2_FONT   = 36
$CFG_T2_TEXT   = "0 210 255 255"      # cyan text
$CFG_T2_BG     = ""                   # no background
$CFG_T2_BORDER = "0 150 220 255"      # blue border
$CFG_T2_SOUND  = "PlayAlertSound 3 200"
$CFG_T2_ICON   = "MinimapIcon 2 Blue Circle"
$CFG_T2_BEAM   = "PlayEffect Blue Temp"

# --- T3 Colored, No Beam ---
$CFG_T3_FONT   = 32
$CFG_T3_TEXT   = "80 220 100 255"     # light green text
$CFG_T3_BG     = ""
$CFG_T3_BORDER = "50 160 70 255"      # green border
$CFG_T3_SOUND  = ""                   # set when importing a NeverSink style
$CFG_T3_ICON   = ""
$CFG_T3_BEAM   = ""

# --- T4 Plain / Visible but Quiet ---
$CFG_T4_FONT   = 32
$CFG_T4_TEXT   = "200 200 200 255"    # light gray text
$CFG_T4_BG     = ""
$CFG_T4_BORDER = ""
$CFG_T4_SOUND  = ""
$CFG_T4_ICON   = ""
$CFG_T4_BEAM   = ""

# --- Early Game: always show these crafting orbs regardless of price ---
#   They matter for progression even when economically near-worthless.
$CFG_EARLY_ALWAYS_SHOW = @(
    "Orb of Transmutation"
    "Orb of Augmentation"
    "Regal Orb"
)

# --- NeverSink style presets (fetched on demand from GitHub raw, cached 30 min) ---
#   Keys are display names shown in the style menu.
#   All use the 1-REGULAR strictness variant — only visual style is parsed, not show/hide rules.
$CFG_NS_STYLES = [ordered]@{
    "NeverSink Default"      = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/NeverSink%27s%20filter%202%20-%201-REGULAR.filter"
    "NeverSink Aura"         = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/(STYLE)%20AURA/NeverSink%27s%20filter%202%20-%201-REGULAR%20(aura)%20.filter"
    "NeverSink Cobalt"       = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/(STYLE)%20COBALT/NeverSink%27s%20filter%202%20-%201-REGULAR%20(cobalt)%20.filter"
    "NeverSink CustomSounds" = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/(STYLE)%20CUSTOMSOUNDS/NeverSink%27s%20filter%202%20-%201-REGULAR%20(customsounds)%20.filter"
    "NeverSink DarkMode"     = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/(STYLE)%20DARKMODE/NeverSink%27s%20filter%202%20-%201-REGULAR%20(darkmode)%20.filter"
    "NeverSink Mythic"       = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/(STYLE)%20MYTHIC/NeverSink%27s%20filter%202%20-%201-REGULAR%20(mythic)%20.filter"
    "NeverSink Vaal"         = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/(STYLE)%20VAAL/NeverSink%27s%20filter%202%20-%201-REGULAR%20(vaal)%20.filter"
    "NeverSink Zen"          = "https://raw.githubusercontent.com/NeverSinkDev/NeverSink-Filter-for-PoE2/main/(STYLE)%20ZEN/NeverSink%27s%20filter%202%20-%201-REGULAR%20(zen)%20.filter"
}

# ============================================================================
# HELPER / UTILITY FUNCTIONS
# ============================================================================

function Write-Banner {
    Write-Host ""
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "  PoE2 Economy Loot Filter Generator     " -ForegroundColor Cyan
    Write-Host "  Data: poe2scout.com  |  PS 5.1         " -ForegroundColor Cyan
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host ""
}

function Write-Step  { param([string]$Msg) Write-Host ">> $Msg" -ForegroundColor Yellow }
function Write-OK    { param([string]$Msg) Write-Host "   OK : $Msg" -ForegroundColor Green }
function Write-Warn  { param([string]$Msg) Write-Host "   !! : $Msg" -ForegroundColor DarkYellow }
function Write-Fatal { param([string]$Msg) Write-Host "ERROR : $Msg" -ForegroundColor Red }

# ============================================================================
# API / CACHE FUNCTIONS
# ============================================================================

function Invoke-CachedGet {
    <#
    .SYNOPSIS  Fetches $Url and caches the result as JSON.
               On subsequent calls within $CFG_CACHE_TTL_MIN, returns cached data.
               Falls back to stale cache if the API is unreachable.
    #>
    param(
        [Parameter(Mandatory)][string]$Url,
        [Parameter(Mandatory)][string]$CacheKey
    )

    # Ensure cache directory exists
    if (-not (Test-Path $CFG_CACHE_DIR)) {
        New-Item -ItemType Directory -Path $CFG_CACHE_DIR -Force | Out-Null
    }

    $cacheFile = Join-Path $CFG_CACHE_DIR "$CacheKey.json"

    # Return cached data if fresh
    if (Test-Path $cacheFile) {
        $ageMin = ((Get-Date) - (Get-Item $cacheFile).LastWriteTime).TotalMinutes
        if ($ageMin -lt $CFG_CACHE_TTL_MIN) {
            Write-OK "Cache hit : $CacheKey ($([math]::Round($ageMin,1)) min old)"
            return (Get-Content -Path $cacheFile -Raw | ConvertFrom-Json)
        }
    }

    # Rate-limit: 500 ms between live requests
    Start-Sleep -Milliseconds 500

    try {
        Write-Step "Fetching live : $CacheKey ..."
        $data = Invoke-RestMethod -Uri $Url -UserAgent $CFG_API_USERAGENT -TimeoutSec 30

        # Persist to cache
        $json = $data | ConvertTo-Json -Depth 15 -Compress
        [System.IO.File]::WriteAllText(
            $cacheFile,
            $json,
            [System.Text.UTF8Encoding]::new($false)   # UTF-8, no BOM
        )
        Write-OK "Fetched and cached : $CacheKey"
        return $data
    }
    catch {
        if (Test-Path $cacheFile) {
            Write-Warn "API unreachable — using stale cache for '$CacheKey'. ($($_.Exception.Message))"
            return (Get-Content -Path $cacheFile -Raw | ConvertFrom-Json)
        }
        throw "Cannot reach poe2scout.com and no local cache exists for '$CacheKey'.`nCheck your internet connection and try again.`nDetails: $($_.Exception.Message)"
    }
}

function Invoke-CachedGetText {
    <#
    .SYNOPSIS  Like Invoke-CachedGet but stores and returns raw text (not JSON).
               Used for fetching NeverSink .filter files from GitHub.
    #>
    param(
        [Parameter(Mandatory)][string]$Url,
        [Parameter(Mandatory)][string]$CacheKey
    )

    if (-not (Test-Path $CFG_CACHE_DIR)) {
        New-Item -ItemType Directory -Path $CFG_CACHE_DIR -Force | Out-Null
    }

    $cacheFile = Join-Path $CFG_CACHE_DIR "$CacheKey.txt"

    if (Test-Path $cacheFile) {
        $ageMin = ((Get-Date) - (Get-Item $cacheFile).LastWriteTime).TotalMinutes
        if ($ageMin -lt $CFG_CACHE_TTL_MIN) {
            Write-OK "Cache hit : $CacheKey ($([math]::Round($ageMin,1)) min old)"
            return (Get-Content -Path $cacheFile -Raw -Encoding UTF8)
        }
    }

    Start-Sleep -Milliseconds 300

    try {
        Write-Step "Fetching : $CacheKey ..."
        $resp = Invoke-WebRequest -Uri $Url -UserAgent $CFG_API_USERAGENT -TimeoutSec 30
        $text = $resp.Content
        $enc  = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllText($cacheFile, $text, $enc)
        Write-OK "Cached : $CacheKey"
        return $text
    }
    catch {
        if (Test-Path $cacheFile) {
            Write-Warn "Fetch failed — using stale cache for '$CacheKey'. ($($_.Exception.Message))"
            return (Get-Content -Path $cacheFile -Raw -Encoding UTF8)
        }
        throw "Cannot fetch style '$CacheKey': $($_.Exception.Message)"
    }
}

function Get-Leagues {
    return Invoke-CachedGet -Url "$CFG_API_BASE/$CFG_API_REALM/Leagues" -CacheKey "leagues"
}

function Get-CurrentLeagueShortName {
    param($Leagues)
    $cur = $Leagues | Where-Object { $_.IsCurrent -eq $true } | Select-Object -First 1
    if ($cur) { return $cur.ShortName }
    return $null
}

function Get-DivinePrice {
    param($Leagues, [string]$ShortName)
    $lg = $Leagues | Where-Object { $_.ShortName -eq $ShortName } | Select-Object -First 1
    if (-not $lg) { throw "League '$ShortName' not found in API response." }
    return [double]$lg.DivinePrice
}

function Get-LeagueDisplayName {
    param($Leagues, [string]$ShortName)
    $lg = $Leagues | Where-Object { $_.ShortName -eq $ShortName } | Select-Object -First 1
    if ($lg) { return $lg.Value }
    return $ShortName
}

function Get-Items {
    param([string]$LeagueShortName)
    $url = "$CFG_API_BASE/$CFG_API_REALM/Leagues/$LeagueShortName/Items"
    return Invoke-CachedGet -Url $url -CacheKey "items_$LeagueShortName"
}

# ============================================================================
# TIER ASSIGNMENT
# ============================================================================

function Get-Tier {
    <#
    .SYNOPSIS  Returns the tier label for an item given its value as a fraction
               of one Divine Orb and the context's hide floor.
    #>
    param([double]$Frac, [double]$Floor)

    if ($Frac -lt $Floor)        { return "Hidden" }
    if ($Frac -ge $CFG_T0_MIN)  { return "T0" }
    if ($Frac -ge $CFG_T1_MIN)  { return "T1" }
    if ($Frac -ge $CFG_T2_MIN)  { return "T2" }
    if ($Frac -ge $CFG_T3_MIN)  { return "T3" }
    return "T4"
}

# ============================================================================
# FILTER BLOCK BUILDERS
# ============================================================================

function Format-BtList {
    <# Returns:  "Name1" "Name2" "Name3"  (for BaseType == ...) #>
    param([string[]]$Names)
    return ($Names | ForEach-Object { "`"$_`"" }) -join " "
}

function Get-TierStyle {
    param([string]$Tier)
    switch ($Tier) {
        "T0" { return @{ Font=$CFG_T0_FONT; Text=$CFG_T0_TEXT; Bg=$CFG_T0_BG; Border=$CFG_T0_BORDER; Sound=$CFG_T0_SOUND; Icon=$CFG_T0_ICON; Beam=$CFG_T0_BEAM } }
        "T1" { return @{ Font=$CFG_T1_FONT; Text=$CFG_T1_TEXT; Bg=$CFG_T1_BG; Border=$CFG_T1_BORDER; Sound=$CFG_T1_SOUND; Icon=$CFG_T1_ICON; Beam=$CFG_T1_BEAM } }
        "T2" { return @{ Font=$CFG_T2_FONT; Text=$CFG_T2_TEXT; Bg=$CFG_T2_BG; Border=$CFG_T2_BORDER; Sound=$CFG_T2_SOUND; Icon=$CFG_T2_ICON; Beam=$CFG_T2_BEAM } }
        "T3" { return @{ Font=$CFG_T3_FONT; Text=$CFG_T3_TEXT; Bg=$CFG_T3_BG; Border=$CFG_T3_BORDER; Sound=$CFG_T3_SOUND; Icon=$CFG_T3_ICON; Beam=$CFG_T3_BEAM } }
        "T4" { return @{ Font=$CFG_T4_FONT; Text=$CFG_T4_TEXT; Bg=$CFG_T4_BG; Border=$CFG_T4_BORDER; Sound=$CFG_T4_SOUND; Icon=$CFG_T4_ICON; Beam=$CFG_T4_BEAM } }
        default { throw "Unknown tier: $Tier" }
    }
}

function New-ShowBlock {
    <#
    .SYNOPSIS  Emits a PoE2 filter Show block for the given tier and name list.
    .PARAMETER RarityLine   Optional rarity condition, e.g. "Rarity == Unique"
    .PARAMETER ExtraLine    Optional extra condition line (already tab-indented)
    #>
    param(
        [string]$Tier,
        [string[]]$BaseTypes,
        [string]$Comment   = "",
        [string]$RarityLine = "",
        [string]$ExtraLine  = ""
    )

    if (-not $BaseTypes -or $BaseTypes.Count -eq 0) { return "" }

    $s  = Get-TierStyle -Tier $Tier
    $bt = Format-BtList -Names $BaseTypes

    $lines = [System.Collections.Generic.List[string]]::new()
    $suffix = if ($Comment) { "  # $Comment" } else { "" }
    $lines.Add("Show$suffix")
    if ($RarityLine) { $lines.Add("`t$RarityLine") }
    if ($ExtraLine)  { $lines.Add("`t$ExtraLine") }
    $lines.Add("`tBaseType == $bt")
    $lines.Add("`tSetFontSize $($s.Font)")
    $lines.Add("`tSetTextColor $($s.Text)")
    if ($s.Bg)     { $lines.Add("`tSetBackgroundColor $($s.Bg)") }
    if ($s.Border) { $lines.Add("`tSetBorderColor $($s.Border)") }
    if ($s.Sound)  { $lines.Add("`t$($s.Sound)") }
    if ($s.Icon)   { $lines.Add("`t$($s.Icon)") }
    if ($s.Beam)   { $lines.Add("`t$($s.Beam)") }
    $lines.Add("")

    return ($lines -join "`n")
}

function New-HideBlock {
    <#
    .SYNOPSIS  Emits a PoE2 filter Hide block for the given name list.
    #>
    param(
        [string[]]$BaseTypes,
        [string]$Comment    = "",
        [string]$RarityLine = "",
        [string]$ExtraLine  = ""
    )

    if (-not $BaseTypes -or $BaseTypes.Count -eq 0) { return "" }

    $bt = Format-BtList -Names $BaseTypes

    $lines = [System.Collections.Generic.List[string]]::new()
    $suffix = if ($Comment) { "  # $Comment" } else { "" }
    $lines.Add("Hide$suffix")
    if ($RarityLine) { $lines.Add("`t$RarityLine") }
    if ($ExtraLine)  { $lines.Add("`t$ExtraLine") }
    $lines.Add("`tBaseType == $bt")
    $lines.Add("")

    return ($lines -join "`n")
}

function New-SectionHeader {
    param([string]$Title)
    $bar = "#" + ("=" * 75)
    return "`n$bar`n# $Title`n$bar`n"
}

function New-SubHeader {
    param([string]$Title)
    return "`n# --- $Title ---`n"
}

# ============================================================================
# ECONOMY SECTION — uses live poe2scout prices
# ============================================================================

function Build-EconomySection {
    param(
        $Items,
        [double]$DivinePrice,
        [double]$Floor,
        [string]$ContextName,
        [string]$LeagueDisplay
    )

    # ---- Split items into two groups ----
    # Uniques: have non-null Name AND non-null Type (accessory/armour/weapon/jewel/flask)
    $uniqueCategories = @('accessory','armour','weapon','jewel','flask')

    # Stackable / currency group: everything else that has a usable Text name
    # Skip:  uncutgems (level suffix baked into name — can't filter by level in PoE2 filter),
    #        waystones / maps (handled statically), items with "(Level " in name.
    $skipCategories = @('map','waystones')

    $uniqueItems = $Items | Where-Object {
        $_.CategoryApiId -in $uniqueCategories -and
        $null -ne $_.Name -and $null -ne $_.Type
    }

    $stackItems = $Items | Where-Object {
        $_.CategoryApiId -notin $uniqueCategories -and
        $_.CategoryApiId -notin $skipCategories -and
        $null -ne $_.Text -and $_.Text -ne "" -and
        $_.Text -notmatch '\(Level \d'   # skip level-suffixed gem names
    }

    # ---- Compute frac and assign tiers ----

    # For stacks: one entry per item Text
    $stackTier = @{ T0=@(); T1=@(); T2=@(); T3=@(); T4=@(); Hidden=@() }
    foreach ($item in $stackItems) {
        $price = [double]$item.CurrentPrice
        if ($price -le 0) { continue }
        $frac = $price / $DivinePrice
        $tier = Get-Tier -Frac $frac -Floor $Floor
        $stackTier[$tier] += $item.Text
    }

    # For uniques: group by Type, use the max price across all uniques sharing that base
    $typeMaxPrice = @{}
    foreach ($item in $uniqueItems) {
        $tp = $item.Type
        $pr = [double]$item.CurrentPrice
        if ($pr -le 0) { continue }
        if (-not $typeMaxPrice.ContainsKey($tp) -or $typeMaxPrice[$tp] -lt $pr) {
            $typeMaxPrice[$tp] = $pr
        }
    }

    $uniqTier = @{ T0=@(); T1=@(); T2=@(); T3=@(); T4=@(); Hidden=@() }
    foreach ($tp in $typeMaxPrice.Keys) {
        $frac = $typeMaxPrice[$tp] / $DivinePrice
        $tier = Get-Tier -Frac $frac -Floor $Floor
        $uniqTier[$tier] += $tp
    }

    # ---- Build output ----
    $out = [System.Text.StringBuilder]::new()

    [void]$out.AppendLine($(New-SectionHeader "ECONOMY SECTION — live prices from poe2scout.com"))
    [void]$out.AppendLine("# League  : $LeagueDisplay")
    [void]$out.AppendLine("# Divine  : $([math]::Round($DivinePrice)) Exalted Orbs (fetched at run time)")
    [void]$out.AppendLine("# Context : $ContextName   |   Hide floor: $Floor div")
    [void]$out.AppendLine("# Updated : $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
    [void]$out.AppendLine("#")
    [void]$out.AppendLine("# Tier thresholds (fraction of 1 Divine):")
    [void]$out.AppendLine("#   T0 Jackpot  >= $CFG_T0_MIN div    T1 High  >= $CFG_T1_MIN div")
    [void]$out.AppendLine("#   T2 Beam     >= $CFG_T2_MIN div    T3 Color >= $CFG_T3_MIN div")
    [void]$out.AppendLine("#   T4 Plain    >= $Floor div (floor)  Hidden < $Floor div")
    [void]$out.AppendLine("")

    # T0 — always visible in every context (spec requirement)
    [void]$out.Append($(New-SubHeader "T0 JACKPOT (>= $CFG_T0_MIN div) — ALWAYS FIRES in all contexts"))
    [void]$out.Append($(New-ShowBlock -Tier "T0" -BaseTypes $stackTier["T0"] -Comment "T0 economy items"))
    [void]$out.Append($(New-ShowBlock -Tier "T0" -BaseTypes $uniqTier["T0"]  -RarityLine "Rarity == Unique" -Comment "T0 unique items"))

    # T1
    [void]$out.Append($(New-SubHeader "T1 HIGH VALUE ($CFG_T1_MIN – $CFG_T0_MIN div)"))
    [void]$out.Append($(New-ShowBlock -Tier "T1" -BaseTypes $stackTier["T1"] -Comment "T1 economy items"))
    [void]$out.Append($(New-ShowBlock -Tier "T1" -BaseTypes $uniqTier["T1"]  -RarityLine "Rarity == Unique" -Comment "T1 unique items"))

    # T2
    [void]$out.Append($(New-SubHeader "T2 WORTH A BEAM ($CFG_T2_MIN – $CFG_T1_MIN div)"))
    [void]$out.Append($(New-ShowBlock -Tier "T2" -BaseTypes $stackTier["T2"] -Comment "T2 economy items"))
    [void]$out.Append($(New-ShowBlock -Tier "T2" -BaseTypes $uniqTier["T2"]  -RarityLine "Rarity == Unique" -Comment "T2 unique items"))

    # T3
    [void]$out.Append($(New-SubHeader "T3 COLORED ($CFG_T3_MIN – $CFG_T2_MIN div)"))
    [void]$out.Append($(New-ShowBlock -Tier "T3" -BaseTypes $stackTier["T3"] -Comment "T3 economy items"))
    [void]$out.Append($(New-ShowBlock -Tier "T3" -BaseTypes $uniqTier["T3"]  -RarityLine "Rarity == Unique" -Comment "T3 unique items"))

    # T4 (only populated when floor < 0.01)
    if ($stackTier["T4"].Count -gt 0 -or $uniqTier["T4"].Count -gt 0) {
        [void]$out.Append($(New-SubHeader "T4 PLAIN ($Floor – $CFG_T3_MIN div)"))
        [void]$out.Append($(New-ShowBlock -Tier "T4" -BaseTypes $stackTier["T4"] -Comment "T4 economy items"))
        [void]$out.Append($(New-ShowBlock -Tier "T4" -BaseTypes $uniqTier["T4"]  -RarityLine "Rarity == Unique" -Comment "T4 unique items"))
    }

    # Early Game always-show crafting orbs (override the hide block below)
    if ($ContextName -eq "Early Game") {
        [void]$out.Append($(New-SubHeader "EARLY GAME OVERRIDE — crafting orbs always visible"))
        [void]$out.AppendLine("# These show even if priced below the floor because they matter for progression.")

        $craftLines = [System.Collections.Generic.List[string]]::new()
        $craftLines.Add("Show  # Always-show crafting orbs (Early Game)")
        $craftLines.Add("`tBaseType == $(Format-BtList -Names $CFG_EARLY_ALWAYS_SHOW)")
        $craftLines.Add("`tSetFontSize $CFG_T3_FONT")
        $craftLines.Add("`tSetTextColor $CFG_T3_TEXT")
        if ($CFG_T3_BORDER) { $craftLines.Add("`tSetBorderColor $CFG_T3_BORDER") }
        $craftLines.Add("")
        [void]$out.Append(($craftLines -join "`n"))
    }

    # Hide block for all economy-priced items below the floor
    # Because the Show blocks above come first, items above the floor are already
    # matched and won't reach this Hide block.
    [void]$out.Append($(New-SubHeader "HIDE: economy items below the $ContextName floor ($Floor div)"))
    [void]$out.AppendLine("# Items already shown above won't reach this block (first-match wins).")

    # Collect ALL priced stackable names (hidden or not) for the catch-all hide
    # Only the ones that were NOT shown above (i.e. in Hidden bucket) land here.
    [void]$out.Append($(New-HideBlock -BaseTypes $stackTier["Hidden"] -Comment "Below-floor economy items"))
    [void]$out.Append($(New-HideBlock -BaseTypes $uniqTier["Hidden"]  -RarityLine "Rarity == Unique" -Comment "Below-floor unique items"))

    return $out.ToString()
}

# ============================================================================
# HEURISTIC SECTION — static rules for rares, bases, flasks, gems, waystones
# ============================================================================

function Build-HeuristicSection {
    param([string]$ContextName)

    $out = [System.Text.StringBuilder]::new()

    [void]$out.AppendLine($(New-SectionHeader "HEURISTIC SECTION — static rules (not economy-driven)"))
    [void]$out.AppendLine("# These rules cover items that poe2scout cannot price (random-affix rares,")
    [void]$out.AppendLine("# uncut gems, waystones) and essentials like gold and flasks.")
    [void]$out.AppendLine("# Context: $ContextName")
    [void]$out.AppendLine("")

    # ---- Gold ----
    [void]$out.Append($(New-SubHeader "GOLD"))
    [void]$out.AppendLine(@"
Show  # Gold — large piles
	StackSize >= 1000
	BaseType == "Gold"
	SetFontSize 38
	SetTextColor 255 255 255 255
	SetBorderColor 255 200 0 255
	SetBackgroundColor 20 20 0 180
	PlayEffect Orange Temp
	MinimapIcon 1 Yellow Cross

Show  # Gold — all other piles
	BaseType == "Gold"
	SetFontSize 30
	SetTextColor 200 180 100 255

"@)

    # ---- Uncut Gems ----
    # Priced per level on poe2scout but in-game BaseType is just "Uncut X Gem"
    # with no way to filter by gem level — show all with a mid-tier look.
    [void]$out.Append($(New-SubHeader "UNCUT GEMS (always show — economy-level visual)"))
    [void]$out.AppendLine(@"
Show  # Uncut gems — all levels, always highlighted
	BaseType == "Uncut Skill Gem" "Uncut Support Gem" "Uncut Spirit Gem"
	SetFontSize 36
	SetTextColor 50 200 100 255
	SetBorderColor 30 150 70 255
	PlayAlertSound 2 200
	MinimapIcon 2 Green Circle
	PlayEffect Green Temp

"@)

    # ---- Skill & Support Gems (linker gems, regular gems) ----
    [void]$out.Append($(New-SubHeader "SKILL AND SUPPORT GEMS"))
    [void]$out.AppendLine(@"
Show  # Skill and support gems — always worth picking up
	Class == "Skill Gems" "Support Gems"
	SetFontSize 34
	SetTextColor 50 200 100 255
	SetBorderColor 30 150 70 255

"@)

    # ---- Waystones ----
    [void]$out.Append($(New-SubHeader "WAYSTONES"))
    switch ($ContextName) {
        "Early Game" {
            [void]$out.AppendLine(@"
Show  # Waystones — all tiers during leveling
	Class == "Waystones"
	SetFontSize 32
	SetTextColor 150 200 220 255
	SetBorderColor 80 140 180 255

"@)
        }
        "Early Endgame" {
            [void]$out.AppendLine(@"
Show  # Waystones — tier 11+ (endgame maps)
	WaystoneTier >= 11
	Class == "Waystones"
	SetFontSize 34
	SetTextColor 150 200 220 255
	SetBorderColor 80 140 180 255
	PlayAlertSound 3 150
	MinimapIcon 2 Blue Square

Show  # Waystones — lower tiers, plain
	Class == "Waystones"
	SetFontSize 30
	SetTextColor 120 160 180 255

"@)
        }
        "Uber Endgame" {
            [void]$out.AppendLine(@"
Show  # Waystones — tier 14+ (uber maps)
	WaystoneTier >= 14
	Class == "Waystones"
	SetFontSize 38
	SetTextColor 150 220 255 255
	SetBorderColor 100 170 230 255
	PlayAlertSound 3 200
	MinimapIcon 1 Blue Square
	PlayEffect Blue Temp

Show  # Waystones — tier 11-13
	WaystoneTier >= 11
	Class == "Waystones"
	SetFontSize 33
	SetTextColor 130 180 210 255
	SetBorderColor 80 130 170 255

Hide  # Waystones — sub-11 hidden in Uber endgame
	Class == "Waystones"

"@)
        }
    }

    # ---- Flasks ----
    [void]$out.Append($(New-SubHeader "FLASKS AND CHARMS"))
    switch ($ContextName) {
        "Early Game" {
            [void]$out.AppendLine(@"
Show  # Magic flasks and charms — critical while leveling
	Rarity == Magic
	Class == "Life Flasks" "Mana Flasks" "Charms"
	SetFontSize 32
	SetTextColor 100 180 255 255
	SetBorderColor 60 120 200 255

Show  # Normal flasks — useful while leveling
	Rarity == Normal
	Class == "Life Flasks" "Mana Flasks"
	SetFontSize 30
	SetTextColor 150 200 180 255

"@)
        }
        "Early Endgame" {
            [void]$out.AppendLine(@"
Show  # Magic flasks and charms
	Rarity == Magic
	Class == "Life Flasks" "Mana Flasks" "Charms"
	SetFontSize 32
	SetTextColor 100 180 255 255
	SetBorderColor 60 120 200 255

Hide  # Normal flasks — outclassed by magic in endgame
	Rarity == Normal
	Class == "Life Flasks" "Mana Flasks"

"@)
        }
        "Uber Endgame" {
            [void]$out.AppendLine(@"
Show  # Magic/Rare charms — Uber endgame still needs them
	Class == "Charms"
	Rarity == Magic Rare
	SetFontSize 32
	SetTextColor 100 180 255 255
	SetBorderColor 60 120 200 255

Hide  # Life and mana flasks hidden in Uber endgame
	Class == "Life Flasks" "Mana Flasks"

"@)
        }
    }

    # ---- Jewels ----
    [void]$out.Append($(New-SubHeader "JEWELS"))
    switch ($ContextName) {
        "Early Game" {
            [void]$out.AppendLine(@"
Show  # Rare jewels — always check
	Rarity == Rare
	Class == "Jewels"
	SetFontSize 34
	SetTextColor 255 200 100 255
	SetBorderColor 180 130 40 255

"@)
        }
        "Early Endgame" {
            [void]$out.AppendLine(@"
Show  # Rare jewels — always check
	Rarity == Rare
	Class == "Jewels"
	SetFontSize 34
	SetTextColor 255 200 100 255
	SetBorderColor 180 130 40 255

"@)
        }
        "Uber Endgame" {
            [void]$out.AppendLine(@"
Show  # Rare jewels at ilvl 80+ — top crafting tier
	Rarity == Rare
	ItemLevel >= 80
	Class == "Jewels"
	SetFontSize 36
	SetTextColor 255 200 100 255
	SetBorderColor 200 150 40 255
	PlayAlertSound 3 150
	MinimapIcon 2 Yellow Diamond

Show  # Rare jewels at any ilvl — still useful
	Rarity == Rare
	Class == "Jewels"
	SetFontSize 32
	SetTextColor 220 170 80 255

"@)
        }
    }

    # ---- Rares & Bases ----
    [void]$out.Append($(New-SubHeader "RARES AND BASES"))
    switch ($ContextName) {

        "Early Game" {
            [void]$out.AppendLine(@"
# Early Game: show ALL rares — anything could be an upgrade at this stage.
# Broad class coverage, no ItemLevel restriction.

Show  # Rares — jewellery (always pick up)
	Rarity == Rare
	Class == "Amulets" "Rings" "Belts"
	SetFontSize 34
	SetTextColor 255 200 100 255
	SetBorderColor 180 130 40 255

Show  # Rares — all armour and weapons
	Rarity == Rare
	Class == "Body Armours" "Helmets" "Gloves" "Boots" "Shields" "Bucklers" "Foci" "One Hand Maces" "Sceptres" "Wands" "Staves" "Quarterstaves" "Bows" "Crossbows" "Spears" "Two Hand Maces" "Quivers"
	SetFontSize 32
	SetTextColor 255 180 80 255
	SetBorderColor 160 110 30 255

# Hide normal/magic gear — clutter while leveling
Hide
	Rarity == Normal Magic
	Class == "Body Armours" "Helmets" "Gloves" "Boots" "Shields" "Bucklers" "Foci" "One Hand Maces" "Sceptres" "Wands" "Staves" "Quarterstaves" "Bows" "Crossbows" "Spears" "Two Hand Maces" "Quivers"

"@)
        }

        "Early Endgame" {
            [void]$out.AppendLine(@"
# Early Endgame: focus on ilvl 60+ rares. Jewellery always picked up.

Show  # Rares — jewellery (always pick up)
	Rarity == Rare
	Class == "Amulets" "Rings" "Belts"
	SetFontSize 34
	SetTextColor 255 200 100 255
	SetBorderColor 180 130 40 255

Show  # Rares — armour and weapons at ilvl 60+
	Rarity == Rare
	ItemLevel >= 60
	Class == "Body Armours" "Helmets" "Gloves" "Boots" "Shields" "Bucklers" "Foci" "One Hand Maces" "Sceptres" "Wands" "Staves" "Quarterstaves" "Bows" "Crossbows" "Spears" "Two Hand Maces" "Quivers"
	SetFontSize 32
	SetTextColor 255 180 80 255
	SetBorderColor 160 110 30 255

# Hide sub-60 gear and all normal/magic gear
Hide
	Rarity == Rare
	ItemLevel <= 59
	Class == "Body Armours" "Helmets" "Gloves" "Boots" "Shields" "Bucklers" "Foci" "One Hand Maces" "Sceptres" "Wands" "Staves" "Quarterstaves" "Bows" "Crossbows" "Spears" "Two Hand Maces" "Quivers"

Hide
	Rarity == Normal Magic
	Class == "Amulets" "Rings" "Belts" "Body Armours" "Helmets" "Gloves" "Boots" "Shields" "Bucklers" "Foci" "One Hand Maces" "Sceptres" "Wands" "Staves" "Quarterstaves" "Bows" "Crossbows" "Spears" "Two Hand Maces" "Quivers"

"@)
        }

        "Uber Endgame" {
            [void]$out.AppendLine(@"
# Uber Endgame: only the best. ilvl 80+ rares in top classes only.

Show  # Rares — jewellery at ilvl 80+ (top crafting priority)
	Rarity == Rare
	ItemLevel >= 80
	Class == "Amulets" "Rings" "Belts"
	SetFontSize 36
	SetTextColor 255 200 100 255
	SetBorderColor 200 150 40 255
	PlayAlertSound 3 150
	MinimapIcon 2 Yellow Circle

Show  # Rares — jewellery below ilvl 80 (still worth a look)
	Rarity == Rare
	Class == "Amulets" "Rings" "Belts"
	SetFontSize 32
	SetTextColor 220 170 80 255

Show  # Rares — top armour pieces at ilvl 80+
	Rarity == Rare
	ItemLevel >= 80
	Class == "Body Armours" "Helmets" "Gloves" "Boots"
	SetFontSize 32
	SetTextColor 200 150 60 255
	SetBorderColor 150 100 30 255

Show  # Rares — best caster/hybrid weapons at ilvl 80+
	Rarity == Rare
	ItemLevel >= 80
	Class == "Sceptres" "Wands" "Staves" "Quarterstaves"
	SetFontSize 32
	SetTextColor 200 150 60 255
	SetBorderColor 150 100 30 255

# Hide everything else — strict endgame
Hide
	Rarity == Rare
	Class == "Shields" "Bucklers" "Foci" "One Hand Maces" "Bows" "Crossbows" "Spears" "Two Hand Maces" "Quivers"

Hide
	Rarity == Rare
	ItemLevel <= 79
	Class == "Body Armours" "Helmets" "Gloves" "Boots" "Sceptres" "Wands" "Staves" "Quarterstaves"

Hide
	Rarity == Normal Magic
	Class == "Amulets" "Rings" "Belts" "Body Armours" "Helmets" "Gloves" "Boots" "Shields" "Bucklers" "Foci" "One Hand Maces" "Sceptres" "Wands" "Staves" "Quarterstaves" "Bows" "Crossbows" "Spears" "Two Hand Maces" "Quivers"

"@)
        }
    }

    return $out.ToString()
}

# ============================================================================
# FULL FILTER ASSEMBLY
# ============================================================================

function Build-FilterFile {
    param(
        [string]$EconomySection,
        [string]$HeuristicSection,
        [string]$ContextName,
        [string]$LeagueDisplay,
        [string]$StyleName = "Built-in"
    )

    $header = @"
#===========================================================================
# PATH OF EXILE 2 — ECONOMY LOOT FILTER
# Generated by: poe2-filter-gen.ps1
# League  : $LeagueDisplay
# Context : $ContextName
# Style   : $StyleName
# Date    : $(Get-Date -Format 'yyyy-MM-dd HH:mm')
#
# To refresh prices: re-run RunFilter.bat (or poe2-filter-gen.ps1)
# To use in-game  : Escape -> Options -> Game -> Filters -> select this file
#===========================================================================

"@

    return $header + $EconomySection + "`n" + $HeuristicSection
}

function Save-Filter {
    param([string]$Content, [string]$Path)

    $dir = Split-Path $Path -Parent
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }

    # UTF-8 without BOM — most compatible with PoE2
    $enc = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($Path, $Content, $enc)
}

# ============================================================================
# STYLE IMPORT  (NeverSink / FilterBlade / built-in)
# ============================================================================

function Read-NeverSinkStyles {
    <#
    .SYNOPSIS  Parses a NeverSink .filter file and extracts per-tier visual styles.
    .NOTES     Scans for blocks tagged $tier->s (T0), ->a (T1), ->b (T2), ->c (T3).
               Skips Continue blocks (they layer onto adjacent blocks and can't stand alone).
               Returns a hashtable keyed by tier name ("T0".."T3"), each value being a
               hashtable with keys: Font, Text, Bg, Border, Sound, Icon, Beam.
    #>
    param([Parameter(Mandatory)][string]$FilterText)

    $tagToTier = @{ "s"="T0"; "a"="T1"; "b"="T2"; "c"="T3" }
    $captured  = @{}   # tags already committed so we take only the first clean block per tier
    $result    = @{}

    $lines     = $FilterText -split "`r?`n"
    $inBlock   = $false
    $blockTag  = ""
    $hasCont   = $false
    # All style fields default to "" so missing directives clear the equivalent built-in setting
    $style     = @{}

    foreach ($line in $lines) {
        if ($line -match '^(Show|Hide)\b') {
            # Commit the previous block if it had a font size and no Continue
            if ($inBlock -and $blockTag -and -not $hasCont -and $style["Font"] -and
                -not $captured.ContainsKey($blockTag)) {
                $result[$tagToTier[$blockTag]] = $style
                $captured[$blockTag] = $true
            }

            $inBlock  = $false
            $blockTag = ""
            $hasCont  = $false
            $style    = @{ Font=0; Text=""; Bg=""; Border=""; Sound=""; Icon=""; Beam="" }

            if ($line -match '\$tier->([a-z]+)') {
                $tag = $Matches[1]
                if ($tagToTier.ContainsKey($tag) -and -not $captured.ContainsKey($tag)) {
                    $inBlock  = $true
                    $blockTag = $tag
                }
            }
        }
        elseif ($inBlock) {
            if      ($line -match '^\s+Continue\b')                     { $hasCont = $true }
            elseif  ($line -match '^\s+SetFontSize\s+(\d+)')            { $style["Font"]   = [int]$Matches[1] }
            elseif  ($line -match '^\s+SetTextColor\s+([\d ]+)')        { $style["Text"]   = $Matches[1].Trim() }
            elseif  ($line -match '^\s+SetBackgroundColor\s+([\d ]+)')  { $style["Bg"]     = $Matches[1].Trim() }
            elseif  ($line -match '^\s+SetBorderColor\s+([\d ]+)')      { $style["Border"] = $Matches[1].Trim() }
            elseif  ($line -match '^\s+PlayAlertSound\s+(.+)')          { $style["Sound"]  = "PlayAlertSound " + $Matches[1].Trim() }
            elseif  ($line -match '^\s+PlayEffect\s+(.+)')              { $style["Beam"]   = "PlayEffect " + $Matches[1].Trim() }
            elseif  ($line -match '^\s+MinimapIcon\s+(.+)')             { $style["Icon"]   = "MinimapIcon " + $Matches[1].Trim() }
        }
    }

    # Commit last block in file
    if ($inBlock -and $blockTag -and -not $hasCont -and $style["Font"] -and
        -not $captured.ContainsKey($blockTag)) {
        $result[$tagToTier[$blockTag]] = $style
    }

    return $result
}

function Apply-ImportedStyle {
    <#
    .SYNOPSIS  Overwrites the script-scope CFG_T* variables with values parsed from
               a NeverSink filter block.  Only tiers present in StyleMap are affected;
               T4 is always kept as the built-in plain/quiet style.
    #>
    param(
        [Parameter(Mandatory)][hashtable]$StyleMap,
        [Parameter(Mandatory)][string]$SourceName
    )

    $tierVars = @{
        "T0" = @{ Font="CFG_T0_FONT"; Text="CFG_T0_TEXT"; Bg="CFG_T0_BG"; Border="CFG_T0_BORDER"
                  Sound="CFG_T0_SOUND"; Icon="CFG_T0_ICON"; Beam="CFG_T0_BEAM" }
        "T1" = @{ Font="CFG_T1_FONT"; Text="CFG_T1_TEXT"; Bg="CFG_T1_BG"; Border="CFG_T1_BORDER"
                  Sound="CFG_T1_SOUND"; Icon="CFG_T1_ICON"; Beam="CFG_T1_BEAM" }
        "T2" = @{ Font="CFG_T2_FONT"; Text="CFG_T2_TEXT"; Bg="CFG_T2_BG"; Border="CFG_T2_BORDER"
                  Sound="CFG_T2_SOUND"; Icon="CFG_T2_ICON"; Beam="CFG_T2_BEAM" }
        "T3" = @{ Font="CFG_T3_FONT"; Text="CFG_T3_TEXT"; Bg="CFG_T3_BG"; Border="CFG_T3_BORDER"
                  Sound="CFG_T3_SOUND"; Icon="CFG_T3_ICON"; Beam="CFG_T3_BEAM" }
    }

    $count = 0
    foreach ($tier in @("T0","T1","T2","T3")) {
        if (-not $StyleMap.ContainsKey($tier)) { continue }
        $s    = $StyleMap[$tier]
        $vars = $tierVars[$tier]

        # Font is an integer; all others are strings
        Set-Variable -Name $vars["Font"]   -Value ([int]$s["Font"])   -Scope Script
        Set-Variable -Name $vars["Text"]   -Value ([string]$s["Text"])   -Scope Script
        Set-Variable -Name $vars["Bg"]     -Value ([string]$s["Bg"])     -Scope Script
        Set-Variable -Name $vars["Border"] -Value ([string]$s["Border"]) -Scope Script
        Set-Variable -Name $vars["Sound"]  -Value ([string]$s["Sound"])  -Scope Script
        Set-Variable -Name $vars["Icon"]   -Value ([string]$s["Icon"])   -Scope Script
        Set-Variable -Name $vars["Beam"]   -Value ([string]$s["Beam"])   -Scope Script
        $count++
    }

    if ($count -gt 0) {
        Write-OK "Style applied : $SourceName ($count tiers imported)"
    } else {
        Write-Warn "No tier styles found in '$SourceName' — check the file format. Using built-in style."
    }
}

# ============================================================================
# INTERACTIVE PROMPTS
# ============================================================================

function Prompt-Context {
    Write-Host "Select your filter context:" -ForegroundColor White
    Write-Host ""
    Write-Host "  1) Early Game      - Broad rules; nearly all priced currency shown." -ForegroundColor Gray
    Write-Host "                       Crafting orbs (Transmute/Aug/Regal) always visible." -ForegroundColor DarkGray
    Write-Host "  2) Early Endgame   - Tighter rules; ilvl 60+ gear, useful currency." -ForegroundColor Gray
    Write-Host "  3) Uber Endgame    - Strict; only high-value items and top ilvl 80+ bases." -ForegroundColor Gray
    Write-Host ""

    do {
        $raw = (Read-Host "Enter 1, 2, or 3").Trim()
    } while ($raw -notin @("1","2","3"))

    switch ($raw) {
        "1" { return @{ Name="Early Game";    Floor=$CFG_FLOOR_EARLY } }
        "2" { return @{ Name="Early Endgame"; Floor=$CFG_FLOOR_ENDGAME } }
        "3" { return @{ Name="Uber Endgame";  Floor=$CFG_FLOOR_UBER } }
    }
}

function Prompt-League {
    param($Leagues)

    # Show only non-HC leagues, current first
    $display = $Leagues |
        Where-Object { $_.ShortName -notmatch 'hc$' } |
        Sort-Object { [int](-not $_.IsCurrent) }

    Write-Host ""
    Write-Host "Select league:" -ForegroundColor White
    Write-Host ""

    $i = 1
    foreach ($lg in $display) {
        $tag   = if ($lg.IsCurrent) { "  [CURRENT LEAGUE]" } else { "" }
        $price = [math]::Round($lg.DivinePrice)
        Write-Host "  $i) $($lg.Value)$tag  (1 Divine = $price exalt)" -ForegroundColor Gray
        $i++
    }
    Write-Host "  $i) Type a league name manually" -ForegroundColor Gray
    Write-Host ""

    do {
        $raw = (Read-Host "Enter 1-$i").Trim()
    } while ($raw -notmatch '^\d+$' -or [int]$raw -lt 1 -or [int]$raw -gt $i)

    if ([int]$raw -eq $i) {
        $manual = (Read-Host "League short name (e.g. runes, hunt, standard)").Trim().ToLower()
        return $manual
    }

    return $display[[int]$raw - 1].ShortName
}

function Prompt-SavePath {
    $default = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "My Games\Path of Exile 2"

    Write-Host ""
    Write-Host "Where should the filter be saved?" -ForegroundColor White
    Write-Host ""
    Write-Host "  1) Default: $default" -ForegroundColor Gray
    Write-Host "  2) Enter a custom folder path" -ForegroundColor Gray
    Write-Host ""

    do {
        $raw = (Read-Host "Enter 1 or 2").Trim()
    } while ($raw -notin @("1","2"))

    if ($raw -eq "2") {
        return (Read-Host "Full path to save folder").Trim()
    }
    return $default
}

function Prompt-Style {
    <#
    .SYNOPSIS  Lets the user pick a visual style.
    .OUTPUTS   The display name of the chosen style (for use in the filter header).
    .NOTES     Fetches NeverSink .filter files from GitHub and parses the tier styles.
               Built-in and custom-file options require no network access.
    #>

    # Build the menu from the ordered lookup table
    $nsKeys  = @($CFG_NS_STYLES.Keys)   # "NeverSink Default", "NeverSink Aura", ...
    $nsCount = $nsKeys.Count             # 8

    Write-Host ""
    Write-Host "Select visual style:" -ForegroundColor White
    Write-Host ""
    Write-Host "  1) Built-in  (gold / cyan / green)" -ForegroundColor Gray
    Write-Host ""
    Write-Host "  -- NeverSink styles (auto-fetched from GitHub, no download needed) --" -ForegroundColor DarkGray

    for ($i = 0; $i -lt $nsCount; $i++) {
        $num   = $i + 2
        $label = $nsKeys[$i]
        $note  = if ($label -match "CustomSounds") { "  (requires custom sounds pack)" } else { "" }
        Write-Host ("  {0,2}) {1}{2}" -f $num, $label, $note) -ForegroundColor Gray
    }

    $customNum = $nsCount + 2   # e.g. 10
    Write-Host ""
    Write-Host ("  {0,2}) Custom file  (path to your FilterBlade .filter export)" -f $customNum) -ForegroundColor Gray
    Write-Host ""

    $valid = (@(1..$customNum) | ForEach-Object { "$_" })
    do {
        $raw = (Read-Host "Enter 1-$customNum").Trim()
    } while ($raw -notin $valid)

    $choice = [int]$raw

    # Option 1: keep built-in
    if ($choice -eq 1) { return "Built-in" }

    # Last option: custom .filter file
    if ($choice -eq $customNum) {
        $path = (Read-Host "Full path to your .filter file").Trim()
        if (-not (Test-Path $path)) {
            Write-Warn "File not found: $path — falling back to built-in style."
            return "Built-in"
        }
        Write-Step "Parsing style from custom file ..."
        $text   = Get-Content -Path $path -Raw -Encoding UTF8
        $styles = Read-NeverSinkStyles -FilterText $text
        Apply-ImportedStyle -StyleMap $styles -SourceName "Custom file"
        return "Custom ($([System.IO.Path]::GetFileName($path)))"
    }

    # Options 2 to (nsCount+1): NeverSink presets
    $styleName = $nsKeys[$choice - 2]
    $url       = $CFG_NS_STYLES[$styleName]
    $cacheKey  = "style_ns_" + ($styleName -replace '[^a-z0-9]','_').ToLower()

    try {
        $text   = Invoke-CachedGetText -Url $url -CacheKey $cacheKey
        $styles = Read-NeverSinkStyles -FilterText $text
        Apply-ImportedStyle -StyleMap $styles -SourceName $styleName
    }
    catch {
        Write-Warn "Could not load '$styleName': $($_.Exception.Message)"
        Write-Warn "Using built-in style instead."
        return "Built-in (fallback)"
    }

    return $styleName
}

# ============================================================================
# ENTRY POINT
# ============================================================================

function Invoke-FilterGenerator {
    try {
        Write-Banner

        # 1. Context
        $ctx = Prompt-Context
        Write-Host ""

        # 2. Fetch leagues
        Write-Step "Connecting to poe2scout.com ..."
        $leagues = Get-Leagues

        # Warn if no current league is flagged (new season not yet indexed)
        $curShort = Get-CurrentLeagueShortName -Leagues $leagues
        if (-not $curShort) {
            Write-Warn "No league is flagged as current — poe2scout may not have indexed the newest league yet."
            Write-Warn "The list below shows the most recent available leagues."
        }

        # 3. League
        $leagueShort = Prompt-League -Leagues $leagues

        # Validate the chosen short name appears in our data
        $leagueObj = $leagues | Where-Object { $_.ShortName -eq $leagueShort } | Select-Object -First 1
        if (-not $leagueObj) {
            Write-Warn "League '$leagueShort' was not found in the leagues list. Proceeding anyway — item data may be empty."
        }

        $divPrice     = Get-DivinePrice -Leagues $leagues -ShortName $leagueShort
        $leagueLabel  = Get-LeagueDisplayName -Leagues $leagues -ShortName $leagueShort

        Write-Host ""
        Write-OK "League  : $leagueLabel"
        Write-OK "Divine  : $([math]::Round($divPrice)) Exalted Orbs"
        Write-OK "Context : $($ctx.Name)  (floor: $($ctx.Floor) div)"
        Write-Host ""

        # 4. Fetch items
        Write-Step "Fetching item prices ..."
        $items = Get-Items -LeagueShortName $leagueShort
        Write-OK "$($items.Count) items loaded"

        # 5. Save path
        $saveDir = Prompt-SavePath

        # 6. Style
        $styleName = Prompt-Style

        # 7. Generate
        Write-Host ""
        Write-Step "Building economy tiers ..."

        $econSection = Build-EconomySection `
            -Items        $items        `
            -DivinePrice  $divPrice     `
            -Floor        $ctx.Floor    `
            -ContextName  $ctx.Name     `
            -LeagueDisplay $leagueLabel

        Write-Step "Building heuristic rules ..."
        $heurSection = Build-HeuristicSection -ContextName $ctx.Name

        $filterText = Build-FilterFile `
            -EconomySection   $econSection  `
            -HeuristicSection $heurSection  `
            -ContextName      $ctx.Name     `
            -LeagueDisplay    $leagueLabel  `
            -StyleName        $styleName

        # 8. Save
        $safeName  = $ctx.Name -replace ' ', '_'
        $fileName  = "PoE2Economy_${safeName}_${leagueShort}.filter"
        $fullPath  = Join-Path $saveDir $fileName

        Write-Step "Saving filter ..."
        Save-Filter -Content $filterText -Path $fullPath

        # 9. Done
        Write-Host ""
        Write-Host "=============================================" -ForegroundColor Green
        Write-Host "  DONE!  Filter saved successfully." -ForegroundColor Green
        Write-Host "=============================================" -ForegroundColor Green
        Write-Host ""
        Write-Host "  File : $fullPath" -ForegroundColor Cyan
        Write-Host ""
        Write-Host "In-game: Escape -> Options -> Game -> Filters" -ForegroundColor White
        Write-Host "         then select:  $fileName" -ForegroundColor Gray
        Write-Host ""
        Write-Host "Tip: Re-run this script any time to refresh prices from the economy." -ForegroundColor DarkGray
        Write-Host ""

    }
    catch {
        Write-Host ""
        Write-Fatal $_
        Write-Host ""
        Write-Host "Possible causes:" -ForegroundColor Yellow
        Write-Host "  - No internet connection" -ForegroundColor Gray
        Write-Host "  - poe2scout.com is temporarily down" -ForegroundColor Gray
        Write-Host "  - Invalid league short name" -ForegroundColor Gray
        Write-Host "  - Save folder does not exist or is not writable" -ForegroundColor Gray
        Write-Host ""
    }
    finally {
        Write-Host "Press any key to exit ..."
        try {
            [void]$Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        } catch {
            Read-Host "Press Enter to exit" | Out-Null
        }
    }
}

# Run it
Invoke-FilterGenerator
