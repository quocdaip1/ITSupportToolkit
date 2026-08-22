function Get-SocketExceptionFromChain {
    [CmdletBinding()]
    param([AllowNull()][System.Exception]$Exception)

    $current = $Exception
    while ($null -ne $current) {
        if ($current -is [System.Net.Sockets.SocketException]) { return $current }
        $current = $current.InnerException
    }
    return $null
}

function Invoke-ExternalTcpProbe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Net.IPAddress]$Target,
        [Parameter(Mandatory)][ValidateRange(1, 65535)][int]$Port,
        [ValidateRange(1, 60000)][int]$TimeoutMilliseconds = 3000,
        [scriptblock]$TcpClientFactory = { New-Object System.Net.Sockets.TcpClient }
    )

    $started = Get-Date
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $client = $null
    $waitHandle = $null
    $status = 'TCP_OTHER_ERROR'
    $topException = $null
    $socketException = $null
    $message = $null
    $operation = "TcpClient.BeginConnect([System.Net.IPAddress] '$($Target.ToString())', $Port) with ${TimeoutMilliseconds}ms timeout"

    try {
        $client = & $TcpClientFactory
        # Target is strongly typed. This selects the IPAddress overload and
        # deliberately provides no hostname-resolution execution path.
        $asyncResult = $client.BeginConnect($Target, $Port, $null, $null)
        $waitHandle = $asyncResult.AsyncWaitHandle
        if (-not $waitHandle.WaitOne($TimeoutMilliseconds, $false)) {
            $status = 'TCP_TIMEOUT'
            $message = 'No TCP connection was established before the configured timeout.'
        }
        else {
            $client.EndConnect($asyncResult)
            $status = 'TCP_CONNECTED'
        }
    }
    catch {
        $topException = $_.Exception
        $socketException = Get-SocketExceptionFromChain -Exception $topException
        $message = $topException.Message
        if ($null -ne $socketException) {
            $status = switch ($socketException.SocketErrorCode) {
                'ConnectionRefused' { 'TCP_CONNECTION_REFUSED' }
                'TimedOut' { 'TCP_TIMEOUT' }
                'NetworkUnreachable' { 'TCP_NETWORK_UNREACHABLE' }
                'HostUnreachable' { 'TCP_HOST_UNREACHABLE' }
                default { 'TCP_OTHER_SOCKET_ERROR' }
            }
        }
    }
    finally {
        $stopwatch.Stop()
        if ($null -ne $waitHandle) { $waitHandle.Dispose() }
        if ($null -ne $client) { $client.Dispose() }
    }

    [PSCustomObject]@{
        Target = $Target.ToString(); Port = $Port; StartTimestamp = $started; EndTimestamp = Get-Date
        ElapsedMilliseconds = $stopwatch.ElapsedMilliseconds; TimeoutMilliseconds = $TimeoutMilliseconds; Status = $status
        ExceptionType = if ($topException) { $topException.GetType().FullName } else { $null }
        SocketExceptionType = if ($socketException) { $socketException.GetType().FullName } else { $null }
        SocketErrorCode = if ($socketException) { [string]$socketException.SocketErrorCode } else { $null }
        ErrorMessage = $message; ExactOperation = $operation
    }
}
