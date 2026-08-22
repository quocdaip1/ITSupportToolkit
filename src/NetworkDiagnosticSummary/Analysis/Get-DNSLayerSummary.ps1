function Get-DNSLayerSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$ModuleResult)

    if ($ModuleResult.ExecutionStatus -eq 'NOT_EXECUTED') {
        return New-LayerSummary DNS 'DNS' NOT_TESTED NOT_EXECUTED NONE `
            'No active DNS inspection query was supplied.' @() @() `
            'DNS resolution was not tested.' `
            @('No DNS resolution evidence was collected.') `
            @('Final IPv4 resolution was successful.', 'Any DNS server, network path, or name is working or failing.') `
            @('Enable an approved DNS inspection query if DNS evidence is required.') `
            $ModuleResult.RawEvidenceReferences $ModuleResult.Errors
    }

    $queries = @($ModuleResult.Data.QueryAnalyses)
    $results = @($queries | ForEach-Object { @($_.Results) })
    $positive = @($results | Where-Object FinalAddressStatus -EQ 'FINAL_A_PRESENT')
    $nameErrors = @($results | Where-Object ResponseClassification -EQ 'DNS_NAME_ERROR')
    $genericErrors = @($results | Where-Object ResponseClassification -EQ 'DNS_QUERY_ERROR')
    $mixed = @($queries | Where-Object {
        $_.DefaultVsDirect.DirectConsistency.State -eq 'MIXED_SERVER_RESULTS' -or
        $_.AddressComparison.State -eq 'DIFFERENT' -or
        $_.ChainComparison.CNAMEComparison.State -eq 'DIFFERENT'
    })

    if ($mixed.Count) {
        $state = 'DISCREPANCY_OBSERVED'
    }
    elseif ($positive.Count -eq $results.Count -and $results.Count) {
        $state = 'EVIDENCE_CONFIRMED'
    }
    elseif ($positive.Count) {
        $state = 'PARTIAL_EVIDENCE'
    }
    elseif ($results.Count) {
        $state = 'TESTED_NOT_CONFIRMED'
    }
    elseif ($ModuleResult.ExecutionStatus -eq 'ERROR') {
        $state = 'EVIDENCE_UNAVAILABLE'
    }
    else {
        $state = 'NOT_TESTED'
    }

    # Select semantic fields from structured V0.5 evidence. Never parse the
    # learning-oriented Interpretation prose to infer DNS success or failure.
    switch ($state) {
        'EVIDENCE_CONFIRMED' {
            $summary = "Final IPv4 DNS evidence was observed in $($positive.Count) result(s)."
            $interpretation = 'Every collected DNS result for the selected query contained final IPv4 address evidence.'
            $proves = @('The selected query produced final IPv4 evidence on the tested DNS paths.')
            $doesNotProve = @('All DNS names or zones work.', 'HTTP, TLS, or applications work.')
            $next = @('If the reported issue continues, review the next protocol or application layer involved.')
        }
        'TESTED_NOT_CONFIRMED' {
            $summary = 'Final IPv4 DNS evidence was not confirmed.'
            if ($nameErrors.Count -eq $results.Count -and $results.Count -gt 0) {
                $interpretation = 'The tested DNS paths returned structured DNS name-error evidence for the selected name.'
                $proves = @('The tested DNS paths returned structured DNS name-error evidence for the selected name.')
                $doesNotProve = @('Final IPv4 resolution was successful.', 'The DNS server, network, or Internet is down.')
                $next = @('Verify the hostname.', 'Verify that the expected DNS record exists.', 'Review the expected DNS zone or view.', 'Compare server-specific evidence for consistency.')
            }
            elseif ($genericErrors.Count -gt 0) {
                $interpretation = 'The DNS query was attempted, but final IPv4 resolution was not confirmed. At least one error has no approved structured semantic mapping.'
                $proves = @('The DNS query was attempted, but final IPv4 resolution was not confirmed.')
                $doesNotProve = @('The DNS server is down.', 'The network or Internet is down.', 'The exact DNS failure type.')
                $next = @('Review the preserved structured error evidence.', 'Compare default-resolver and direct-server results without assuming a root cause.')
            }
            else {
                $interpretation = 'The tested DNS paths did not provide final IPv4 address evidence for the selected name.'
                $proves = @('DNS testing completed, but final IPv4 resolution was not confirmed.')
                $doesNotProve = @('The DNS server is down.', 'The network or Internet is down.', 'The selected name is absent from every DNS view.')
                $next = @('Review the structured response classification and per-path DNS evidence.')
            }
        }
        'DISCREPANCY_OBSERVED' {
            $summary = 'The tested DNS paths produced differing structured evidence.'
            $interpretation = 'Default/direct results, final-address sets, or CNAME-edge evidence differed. Successful and unsuccessful path evidence remains separate.'
            $proves = @('Mixed DNS evidence was observed across the tested paths or comparison dimensions.')
            $doesNotProve = @('All tested DNS paths succeeded.', 'All tested DNS paths failed.', 'One DNS server or path is the root cause.')
            $next = @('Compare default and direct-server results.', 'Review final-address and CNAME comparison evidence.', 'Review server consistency without selecting a root cause prematurely.')
        }
        'PARTIAL_EVIDENCE' {
            $summary = "Final IPv4 address evidence was present in $($positive.Count) of $($results.Count) DNS result(s)."
            $interpretation = 'At least one tested DNS path returned final IPv4 evidence, while other tested paths did not.'
            $proves = @('Final IPv4 evidence exists for at least one tested DNS path, but it was not confirmed across every collected result.')
            $doesNotProve = @('All tested DNS paths succeeded.', 'The differing path is faulty.', 'HTTP, TLS, or applications work.')
            $next = @('Compare the structured results for paths with and without final IPv4 evidence.')
        }
        'EVIDENCE_UNAVAILABLE' {
            $summary = 'DNS evidence could not be evaluated because collection did not produce query results.'
            $interpretation = 'A collection or execution error prevented meaningful DNS result evaluation.'
            $proves = @('The DNS evidence required for this layer summary was unavailable.')
            $doesNotProve = @('DNS resolution succeeded.', 'DNS resolution failed.', 'The DNS server, network, or Internet is down.')
            $next = @('Review the preserved collection errors and determine whether DNS testing can be repeated safely.')
        }
        default {
            $summary = 'DNS query evidence was not produced.'
            $interpretation = 'No DNS query result was available to evaluate.'
            $proves = @('No DNS resolution evidence was established by this run.')
            $doesNotProve = @('Final IPv4 resolution was successful.', 'DNS resolution failed.', 'The DNS server, network, or Internet is down.')
            $next = @('Review why no DNS query result was produced before drawing a DNS conclusion.')
        }
    }

    New-LayerSummary DNS 'DNS' $state $ModuleResult.ExecutionStatus `
        $(if ($state -eq 'EVIDENCE_CONFIRMED') { 'NONE' } else { 'REVIEW' }) `
        $summary $queries @() $interpretation $proves $doesNotProve $next `
        $ModuleResult.RawEvidenceReferences $ModuleResult.Errors
}
