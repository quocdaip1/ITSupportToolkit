function Get-DNSInnerExceptionChain {
    [CmdletBinding()]
    param([AllowNull()][System.Exception]$Exception)
    $items = @()
    $current = if ($null -ne $Exception) { $Exception.InnerException } else { $null }
    while ($null -ne $current) { $items += [PSCustomObject]@{ ExceptionType = $current.GetType().FullName; Message = $current.Message }; $current = $current.InnerException }
    return @($items)
}

function Get-DNSErrorClassification {
    [CmdletBinding()]
    param([AllowNull()][System.Management.Automation.ErrorRecord]$ErrorRecord)

    if ($null -eq $ErrorRecord) { return [PSCustomObject]@{ Classification = 'UNKNOWN_OR_NOT_AVAILABLE'; MappingVerified = $false } }
    # Each entry requires a captured Windows PowerShell 5.1 ErrorRecord and a
    # regression test. No message text participates in this lookup.
    $verifiedStructuredMappings = @{
        'DNS_ERROR_RCODE_NAME_ERROR,Microsoft.DnsClient.Commands.ResolveDnsName' = 'DNS_NAME_ERROR'
    }
    $fqid = [string]$ErrorRecord.FullyQualifiedErrorId
    $classification = if ($verifiedStructuredMappings.ContainsKey($fqid)) {
        $verifiedStructuredMappings[$fqid]
    }
    elseif ($ErrorRecord.Exception -is [System.Management.Automation.CommandNotFoundException] -or
        $ErrorRecord.Exception -is [System.Management.Automation.ParameterBindingException]) {
        'DNS_EXECUTION_ERROR'
    }
    else { 'DNS_QUERY_ERROR' }

    $structuredCode = $null
    foreach ($propertyName in @('ResponseCode', 'RCode', 'DnsResponseCode', 'NativeErrorCode')) {
        if ($null -ne $ErrorRecord.Exception.PSObject.Properties[$propertyName]) { $structuredCode = $ErrorRecord.Exception.$propertyName; break }
    }
    [PSCustomObject]@{
        Classification       = $classification
        MappingVerified      = $verifiedStructuredMappings.ContainsKey($fqid)
        ExceptionType        = $ErrorRecord.Exception.GetType().FullName
        FullyQualifiedErrorId = $fqid
        CategoryInfo         = $ErrorRecord.CategoryInfo
        TargetName           = $ErrorRecord.CategoryInfo.TargetName
        TargetType           = $ErrorRecord.CategoryInfo.TargetType
        InnerExceptionChain  = @(Get-DNSInnerExceptionChain -Exception $ErrorRecord.Exception)
        ErrorDetails         = $ErrorRecord.ErrorDetails
        StructuredDnsCode    = $structuredCode
        RawErrorRecord       = $ErrorRecord
        Interpretation       = if ($classification -eq 'DNS_NAME_ERROR') { 'Structured DNS name-error evidence was returned for the tested name.' } else { 'A DNS query error was captured, but no verified semantic mapping applies to its structured identifier.' }
        Limitation           = if ($classification -eq 'DNS_NAME_ERROR') { 'This does not mean the DNS server, network, or Internet is down. The tested name may be absent from the DNS view that answered the query.' } else { 'The available structured evidence does not justify a more specific DNS response classification.' }
        NextTroubleshootingHypothesis = if ($classification -eq 'DNS_NAME_ERROR') { 'Verify the hostname, expected DNS record, zone or view, stale or deleted record expectations, and server-consistency evidence without treating any one hypothesis as established.' } else { 'Preserve the identifier and compare it with future verified Windows PowerShell 5.1 fixtures.' }
    }
}
