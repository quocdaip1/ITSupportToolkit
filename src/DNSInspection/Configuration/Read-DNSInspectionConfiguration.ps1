function ConvertTo-DNSInspectionQueryName {
    [CmdletBinding()]
    param([AllowNull()][string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name) -or $Name -match '\s|[/\\:]') {
        return [PSCustomObject]@{ Valid = $false; Error = 'Name must be a non-empty DNS name without whitespace, URI syntax, a path, or a port.' }
    }

    $hasRootDot = $Name.EndsWith('.')
    if ($Name.EndsWith('..')) {
        return [PSCustomObject]@{ Valid = $false; Error = 'Multiple trailing root dots are not allowed.' }
    }

    $withoutRoot = if ($hasRootDot) { $Name.Substring(0, $Name.Length - 1) } else { $Name }
    if ([string]::IsNullOrWhiteSpace($withoutRoot) -or $withoutRoot.Contains('..')) {
        return [PSCustomObject]@{ Valid = $false; Error = 'Interior empty DNS labels are not allowed.' }
    }

    $labels = @($withoutRoot.Split('.'))
    foreach ($label in $labels) {
        if ($label.Length -lt 1 -or $label.Length -gt 63 -or $label -notmatch '^[A-Za-z0-9_](?:[A-Za-z0-9_-]*[A-Za-z0-9_])?$') {
            return [PSCustomObject]@{ Valid = $false; Error = "Invalid DNS label: '$label'." }
        }
    }
    if ($withoutRoot.Length -gt 253) {
        return [PSCustomObject]@{ Valid = $false; Error = 'DNS name is too long.' }
    }

    $isShort = $labels.Count -eq 1
    [PSCustomObject]@{
        Valid             = $true
        Error             = $null
        InputName         = $Name
        AbsoluteQueryName = if ($isShort) { $null } else { "$withoutRoot." }
        QueryName         = if ($isShort) { $withoutRoot } else { "$withoutRoot." }
        NameForm          = if ($isShort) { 'SHORT_NAME' } else { 'ABSOLUTE_MULTI_LABEL' }
    }
}

function Read-DNSInspectionConfiguration {
    [CmdletBinding()]
    param([AllowNull()][string]$ConfigurationPath)

    $result = [ordered]@{ Path = $ConfigurationPath; Version = $null; ActiveQueries = @(); DisabledQueries = @(); InvalidQueries = @(); Error = $null }
    if ([string]::IsNullOrWhiteSpace($ConfigurationPath)) { return [PSCustomObject]$result }

    try {
        $resolved = (Resolve-Path -LiteralPath $ConfigurationPath -ErrorAction Stop).Path
        $document = Get-Content -LiteralPath $resolved -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $result.Path = $resolved
        $result.Version = [string]$document.Version
        if ($result.Version -ne '0.5') { throw "Version must be '0.5'." }

        foreach ($query in @($document.Queries | Where-Object { $null -ne $_ })) {
            if (-not [bool]$query.Enabled) { $result.DisabledQueries += $query; continue }
            $errors = @()
            $name = ConvertTo-DNSInspectionQueryName -Name ([string]$query.Name)
            if (-not $name.Valid) { $errors += $name.Error }
            if ([string]$query.QueryType -cne 'A') { $errors += 'V0.5 supports QueryType A only.' }
            $runDefault = [bool]$query.RunDefaultResolver
            $testServers = [bool]$query.TestConfiguredDnsServers
            if (-not $runDefault -and -not $testServers) { $errors += 'At least one query path must be enabled.' }
            if ($name.Valid -and $name.NameForm -eq 'SHORT_NAME' -and (-not $runDefault -or $testServers)) {
                $errors += 'A short name may use the default resolver only.'
            }
            if ($errors.Count) { $result.InvalidQueries += [PSCustomObject]@{ Query = $query; Errors = @($errors) }; continue }

            $result.ActiveQueries += [PSCustomObject]@{
                Enabled                  = $true
                InputName                = $name.InputName
                AbsoluteQueryName        = $name.AbsoluteQueryName
                QueryName                = $name.QueryName
                NameForm                 = $name.NameForm
                QueryType                = 'A'
                RunDefaultResolver       = $runDefault
                TestConfiguredDnsServers = $testServers
                Description              = [string]$query.Description
            }
        }
    }
    catch { $result.Error = $_.Exception.Message; $result.ActiveQueries = @() }

    $result.ActiveQueries = @($result.ActiveQueries)
    $result.DisabledQueries = @($result.DisabledQueries)
    $result.InvalidQueries = @($result.InvalidQueries)
    [PSCustomObject]$result
}

function Test-DNSInspectionConfigurationActive {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Configuration)
    return -not $Configuration.Error -and @($Configuration.ActiveQueries).Count -gt 0
}
