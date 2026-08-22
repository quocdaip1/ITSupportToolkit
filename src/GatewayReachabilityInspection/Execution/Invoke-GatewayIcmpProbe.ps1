function Get-IcmpProbeSummary {
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Attempts = @())

    $successCount = @($Attempts | Where-Object Succeeded -EQ $true).Count
    $failureCount = $Attempts.Count - $successCount
    $packetLossPercent = if ($Attempts.Count -eq 0) {
        $null
    }
    else {
        [Math]::Round(($failureCount / $Attempts.Count) * 100, 2)
    }

    [PSCustomObject]@{
        AttemptCount      = $Attempts.Count
        SuccessCount      = $successCount
        FailureCount      = $failureCount
        PacketLossPercent = $packetLossPercent
        Attempts          = @($Attempts)
    }
}

function Invoke-GatewayIcmpProbe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Gateway,
        [ValidateRange(1, 3)][int]$Count = 3
    )

    $attempts = for ($attemptNumber = 1; $attemptNumber -le $Count; $attemptNumber++) {
        $commandText = "Test-Connection -ComputerName '$Gateway' -Count 1 -ErrorAction Stop"
        try {
            # One request per call preserves the evidence and error for each
            # attempt. The complete V0.3 test is deliberately capped at three.
            $reply = Test-Connection -ComputerName $Gateway -Count 1 -ErrorAction Stop
            $responseTime = if ($null -ne $reply.PSObject.Properties['ResponseTime']) {
                $reply.ResponseTime
            }
            elseif ($null -ne $reply.PSObject.Properties['Latency']) {
                $reply.Latency
            }
            else {
                $null
            }

            [PSCustomObject]@{
                TargetGateway           = $Gateway
                AttemptNumber           = $attemptNumber
                Command                 = $commandText
                Succeeded               = $true
                ResponseTimeMilliseconds = $responseTime
                ReplyAddress            = [string]$reply.Address
                ErrorMessage            = $null
                Timestamp               = Get-Date
                RawOutput               = ($reply | Out-String -Width 4096)
            }
        }
        catch {
            # Failure is evidence, not a reason to discard the other attempts.
            [PSCustomObject]@{
                TargetGateway           = $Gateway
                AttemptNumber           = $attemptNumber
                Command                 = $commandText
                Succeeded               = $false
                ResponseTimeMilliseconds = $null
                ReplyAddress            = $null
                ErrorMessage            = $_.Exception.Message
                Timestamp               = Get-Date
                RawOutput               = ''
            }
        }
    }

    $summary = Get-IcmpProbeSummary -Attempts @($attempts)
    [PSCustomObject]@{
        Gateway          = $Gateway
        AttemptCount     = $summary.AttemptCount
        SuccessCount     = $summary.SuccessCount
        FailureCount     = $summary.FailureCount
        PacketLossPercent = $summary.PacketLossPercent
        Attempts         = $summary.Attempts
    }
}
