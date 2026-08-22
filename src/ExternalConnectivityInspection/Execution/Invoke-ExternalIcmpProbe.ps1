function Invoke-ExternalIcmpProbe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Net.IPAddress]$Target,
        [ValidateRange(1, 3)][int]$Count = 3
    )

    $targetText = $Target.ToString()
    $attempts = for ($number = 1; $number -le $Count; $number++) {
        $exactCommand = "Test-Connection -ComputerName '$targetText' -Count 1 -ErrorAction Stop"
        try {
            $reply = Test-Connection -ComputerName $targetText -Count 1 -ErrorAction Stop
            $responseTime = if ($null -ne $reply.PSObject.Properties['ResponseTime']) { $reply.ResponseTime } elseif ($null -ne $reply.PSObject.Properties['Latency']) { $reply.Latency } else { $null }
            [PSCustomObject]@{ Target = $targetText; AttemptNumber = $number; Timestamp = Get-Date; Success = $true; ResponseTimeMilliseconds = $responseTime; ReplyAddress = [string]$reply.Address; ErrorMessage = $null; RawOutput = ($reply | Out-String -Width 4096); ExactCommand = $exactCommand }
        }
        catch {
            [PSCustomObject]@{ Target = $targetText; AttemptNumber = $number; Timestamp = Get-Date; Success = $false; ResponseTimeMilliseconds = $null; ReplyAddress = $null; ErrorMessage = $_.Exception.Message; RawOutput = ''; ExactCommand = $exactCommand }
        }
    }

    $attempts = @($attempts)
    $successes = @($attempts | Where-Object Success -EQ $true).Count
    [PSCustomObject]@{
        Target = $targetText; AttemptCount = $attempts.Count; SuccessCount = $successes
        FailureCount = $attempts.Count - $successes
        PacketLossPercent = if ($attempts.Count) { [Math]::Round((($attempts.Count - $successes) / $attempts.Count) * 100, 2) } else { $null }
        Attempts = $attempts
    }
}
