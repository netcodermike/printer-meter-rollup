param([Parameter(Mandatory, Position=0)][string]$InputPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Convert-Month($Value) {
    if ($Value -isnot [string] -or $Value -cnotmatch '^[0-9]{4}-[0-9]{2}$') {
        throw 'Months must use YYYY-MM.'
    }
    $month = [DateTime]::MinValue
    if (![DateTime]::TryParseExact($Value, 'yyyy-MM', [CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::None, [ref]$month)) {
        throw 'Months must use YYYY-MM with a valid year and month.'
    }
    return $month
}

function Get-Report($Data) {
    if ($Data -isnot [System.Collections.IDictionary] -or
        $Data.printers -isnot [array] -or $Data.readings -isnot [array]) {
        throw 'Input requires printers and readings arrays and a fromMonth to throughMonth window.'
    }
    $first = Convert-Month $Data.fromMonth
    $last = Convert-Month $Data.throughMonth
    $window = ($last.Year - $first.Year) * 12 + $last.Month - $first.Month + 1
    if ($window -lt 1 -or $window -gt 120) { throw 'Choose a forward window of 1 to 120 months.' }
    $openingMonth = if ($first -gt [DateTime]::MinValue) { $first.AddMonths(-1) }
    $devices = [System.Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($name in $Data.printers) {
        if ($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name) -or $devices.ContainsKey($name)) {
            throw 'Printer IDs must be unique nonblank strings.'
        }
        $devices.Add($name, @{})
    }
    foreach ($reading in $Data.readings) {
        if ($reading -isnot [System.Collections.IDictionary] -or $reading.printer -isnot [string] -or
            !$devices.ContainsKey($reading.printer)) { throw 'A reading references an unknown printer.' }
        $date = Convert-Month $reading.month
        $pages = $reading.pages
        if (($pages -isnot [int] -and $pages -isnot [long]) -or $pages -lt 0 -or $pages -gt 1000000000000) {
            throw 'Page readings must be whole numbers from 0 to 1000000000000.'
        }
        $month = $date.ToString('yyyy-MM', [CultureInfo]::InvariantCulture)
        if (($date -lt $first -and $date -ne $openingMonth) -or $date -gt $last) {
            throw "Reading $month is outside the report window and its opening baseline month."
        }
        $series = $devices[$reading.printer]
        if ($series.ContainsKey($month)) { throw "Duplicate reading $month for $($reading.printer)." }
        $series.Add($month, $pages)
    }

    $reports = [System.Collections.Generic.List[object]]::new()
    $fleetPages = 0L
    $fleetCounted = 0
    $baselineKey = if ($null -ne $openingMonth) { $openingMonth.ToString('yyyy-MM', [CultureInfo]::InvariantCulture) }
    foreach ($name in $Data.printers) {
        $series = $devices[$name]
        $rows = [System.Collections.Generic.List[object]]::new()
        $sum = 0L
        $missing = 0
        $resets = 0
        $previous = if ($baselineKey) { $series[$baselineKey] }
        $counted = 0
        for ($offset = 0; $offset -lt $window; $offset++) {
            $month = $first.AddMonths($offset).ToString('yyyy-MM', [CultureInfo]::InvariantCulture)
            $pages = $series[$month]
            $delta = $null
            if ($null -eq $pages) {
                $missing++
                $state = 'missing'
            } elseif ($null -eq $previous) {
                $state = 'baseline'
            } elseif ($pages -lt $previous) {
                $resets++
                $state = 'counter-reset'
            } else {
                $delta = $pages - $previous
                $sum += $delta
                $counted++
                $state = 'counted'
            }
            $previous = $pages
            $rows.Add([ordered]@{ month=$month; pages=$pages; monthlyDelta=$delta; state=$state })
        }
        $reports.Add([ordered]@{ printer=$name; verifiedIntervalPages=$sum;
            missingMonths=$missing; resets=$resets; months=$rows.ToArray(); countedIntervals=$counted })
        $fleetPages += $sum
        $fleetCounted += $counted
    }
    return [ordered]@{fromMonth=$Data.fromMonth; throughMonth=$Data.throughMonth; devices=$reports.ToArray()
        fleet=[ordered]@{ verifiedIntervalPages=$fleetPages; countedIntervals=$fleetCounted } }
}

try {
    $jsonOptions = @{ AsHashtable = $true; NoEnumerate = $true }
    if ($PSVersionTable.PSVersion -ge [version]'7.5') { $jsonOptions.DateKind = 'String' }
    $inputDocument = Get-Content -LiteralPath $InputPath -Raw | ConvertFrom-Json @jsonOptions
    Get-Report $inputDocument | ConvertTo-Json -Depth 12 -Compress
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
