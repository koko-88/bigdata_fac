param([string]$Action = 'setup')

$ErrorActionPreference = 'Stop'

if ($Action -in @('help', '-h', '--help', '-?')) {
    Write-Host 'Usage: .\dev.ps1 [hdfs | hadoop | python | setup | doctor | run | 1 | 2 | 3 | 4 | test | stop]'
    return
}
if ($Action -notin @('hdfs', 'hadoop', 'python', 'setup', 'doctor', 'run', '1', '2', '3', '4', 'test', 'stop')) {
    throw "Unknown command '$Action'. Run .\dev.ps1 --help."
}
if ($env:OS -ne 'Windows_NT' -or
    ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -and $env:PROCESSOR_ARCHITEW6432 -ne 'AMD64')) {
    throw 'This project launcher requires Windows x64.'
}
$state = Join-Path $PSScriptRoot '.dev'
if ((Test-Path -LiteralPath $state) -and
    ((Get-Item -LiteralPath $state -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw '.dev must be a directory inside the checkout.'
}
$PSNativeCommandUseErrorActionPreference = $false

function Invoke-Checked([string]$program, [string[]]$arguments) {
    & $program @arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$(Split-Path -Leaf $program) $($arguments -join ' ') exited with code $LASTEXITCODE."
    }
}

function Get-Archive([string]$fileName, [string]$url, [string]$algorithm, [string]$digest, [switch]$resume) {
    $folder = (New-Item -ItemType Directory -Path (Join-Path $state 'downloads') -Force).FullName
    $archive = Join-Path $folder $fileName
    if (Test-Path -LiteralPath $archive) {
        if ((Get-FileHash -LiteralPath $archive -Algorithm $algorithm).Hash -eq $digest) { return $archive }
        throw "Checksum mismatch for $archive. Remove that download before retrying."
    }
    $partial = "$archive.partial"
    Write-Host "Downloading $fileName"
    $transfer = @('--fail', '--location', '--silent', '--show-error', '--connect-timeout', '20', '--output', $partial)
    if ($resume) {
        for ($attempt = 1; $attempt -le 16; $attempt++) {
            $before = (Get-Item -LiteralPath $partial -ErrorAction SilentlyContinue).Length
            & curl.exe @transfer --max-time 120 --continue-at - $url
            if ($LASTEXITCODE -eq 0) { break }
            $after = (Get-Item -LiteralPath $partial -ErrorAction SilentlyContinue).Length
            if ($attempt -eq 16 -or $after -le $before) {
                if ($after -and (Get-FileHash -LiteralPath $partial -Algorithm $algorithm).Hash -eq $digest) { break }
                throw "Could not finish downloading $fileName. Run setup again to resume."
            }
            Write-Host "Resuming $fileName from $after bytes."
        }
    } else {
        Invoke-Checked curl.exe ($transfer + @('--max-time', '600', '--retry', '2', $url))
    }
    if ((Get-FileHash -LiteralPath $partial -Algorithm $algorithm).Hash -ne $digest) {
        throw "Checksum mismatch for $partial."
    }
    Move-Item -LiteralPath $partial -Destination $archive
    return $archive
}

function Remove-StagingDirectory([string]$path) {
    $resolved = (Resolve-Path -LiteralPath $path).ProviderPath
    $parent = (Resolve-Path -LiteralPath $state).ProviderPath
    if ((Split-Path -Parent $resolved) -ne $parent -or (Split-Path -Leaf $resolved) -notlike 'install-*') {
        throw "Unexpected staging directory $resolved."
    }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

function Install-PortableTool([string]$folder, [string]$archiveName, [string]$url, [string]$digest,
                              [string]$exe, [int]$strip = 0) {
    $executable = Join-Path $folder $exe
    if (Test-Path -LiteralPath $executable -PathType Leaf) { return $executable }
    if (Test-Path -LiteralPath $folder) { throw "Incomplete installation at $folder." }
    $archive = Get-Archive $archiveName $url SHA256 $digest
    $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
    try {
        $arguments = @('-xf', $archive, '-C', $stage)
        if ($strip) { $arguments += @('--strip-components', [string]$strip) }
        Invoke-Checked tar.exe $arguments
        if (-not (Test-Path -LiteralPath (Join-Path $stage $exe) -PathType Leaf)) {
            throw "$archiveName does not contain $exe."
        }
        Move-Item -LiteralPath $stage -Destination $folder
    } finally {
        if (Test-Path -LiteralPath $stage) { Remove-StagingDirectory $stage }
    }
    return $executable
}

if ($PSVersionTable.PSVersion -lt [version]'7.2') {
    $portablePowerShell = Join-Path $state 'powershell-7.6.10'
    $candidates = @(
        (Join-Path $portablePowerShell 'pwsh.exe')
        (Get-Command pwsh.exe -CommandType Application -All -ErrorAction SilentlyContinue).Source
        (Join-Path $env:ProgramFiles 'PowerShell/7/pwsh.exe')
        (Join-Path $env:USERPROFILE '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')
    )
    foreach ($pwshPath in ($candidates | Select-Object -Unique)) {
        if (-not $pwshPath -or -not (Test-Path -LiteralPath $pwshPath -PathType Leaf)) { continue }
        $version = & $pwshPath -NoProfile -NonInteractive -Command '$PSVersionTable.PSVersion.ToString()' 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $version -or [version]$version -lt [version]'7.2') { continue }
        Write-Host "Continuing in PowerShell $version."
        & $pwshPath -NoProfile -ExecutionPolicy RemoteSigned -File $PSCommandPath $Action
        exit $LASTEXITCODE
    }
    New-Item -ItemType Directory -Path $state -Force | Out-Null
    $bootstrap = [IO.File]::Open((Join-Path $state 'powershell.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $pwshPath = Install-PortableTool $portablePowerShell 'powershell-7.6.10-win-x64.zip' `
            'https://github.com/PowerShell/PowerShell/releases/download/v7.6.10/PowerShell-7.6.10-win-x64.zip' `
            '7d871531806eb1646264e4bbabd9f0c30c23355591bc756bb9909448c29ae166' 'pwsh.exe'
    } finally {
        $bootstrap.Dispose()
    }
    Write-Host 'Continuing in the project PowerShell 7.'
    & $pwshPath -NoProfile -ExecutionPolicy RemoteSigned -File $PSCommandPath $Action
    exit $LASTEXITCODE
}

$venv = Join-Path $PSScriptRoot '.venv'
$python = Join-Path $venv 'Scripts/python.exe'
$hadoopVersion = '3.5.0'
$pysparkVersion = '4.3.0'
$managed = -not $env:HADOOP_CONF_DIR -or $env:HADOOP_CONF_DIR -eq (Join-Path $state "hadoop-$hadoopVersion/etc/hadoop")
$packages = @(
    "pyspark[ml]==$pysparkVersion", 'pandas==2.3.3', 'plotly==6.6.0', 'seaborn==0.13.2',
    'matplotlib==3.10.8', 'nbclient==0.11.0', 'ipykernel==7.4.0', 'pyarrow==23.0.1',
    'scikit-learn==1.10.0', 'ruff==0.17.8', 'pytest==9.2.0'
)
$services = [ordered]@{
    namenode = 'org.apache.hadoop.hdfs.server.namenode.NameNode'
    datanode = 'org.apache.hadoop.hdfs.server.datanode.DataNode'
    resourcemanager = 'org.apache.hadoop.yarn.server.resourcemanager.ResourceManager'
    nodemanager = 'org.apache.hadoop.yarn.server.nodemanager.NodeManager'
}
$runtime = Join-Path $PSScriptRoot 'runtime_logs'
$logs = Join-Path $runtime 'runtime'
$pidDir = $logs
$hadoopData = Join-Path $PSScriptRoot 'hdfs_storage'
$sparkLocal = Join-Path $logs 'spark-local'
$ipythonDir = Join-Path $logs 'ipython'
$jupyterDir = Join-Path $logs 'jupyter'
$matplotlibDir = Join-Path $logs 'matplotlib'
$ruffCacheDir = Join-Path $logs 'ruff-cache'

function Test-Jdk([string]$homePath) {
    if (-not $homePath -or -not (Test-Path -LiteralPath (Join-Path $homePath 'bin/javac.exe') -PathType Leaf)) {
        return $false
    }
    $version = & (Join-Path $homePath 'bin/java.exe') -version 2>&1
    return $LASTEXITCODE -eq 0 -and ($version -join "`n") -match 'version "17[."]'
}

function Set-ProjectJava([bool]$install) {
    $managedJdk = Join-Path $state 'jdk-17'
    if (Test-Jdk $env:JAVA_HOME) { return }
    if (-not (Test-Jdk $managedJdk) -and $install) {
        $url = 'https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_x64_windows_hotspot_17.0.21.1_2.zip'
        $archive = Get-Archive 'jdk-17.zip' $url SHA256 'eafba0944f777abdc74d5aad16049c9b5a1275b6ce99e2939ba9f7f3e6f08c87'
        $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
        try {
            Invoke-Checked tar.exe @('-xf', $archive, '--strip-components', '1', '-C', $stage)
            if (-not (Test-Jdk $stage)) { throw 'Invalid JDK 17 archive.' }
            Move-Item -LiteralPath $stage -Destination $managedJdk
        } finally {
            if (Test-Path -LiteralPath $stage) { Remove-StagingDirectory $stage }
        }
    }
    if (-not (Test-Jdk $managedJdk)) { throw 'JDK 17 is missing. Run .\dev.ps1 setup.' }
    $env:JAVA_HOME = $managedJdk
}

function Test-HadoopFiles([string]$folder) {
    foreach ($file in @('bin/winutils.exe', 'bin/hadoop.dll', 'share/hadoop/common/hadoop-common-3.5.0.jar', 'share/hadoop/tools/lib/hadoop-streaming-3.5.0.jar')) {
        if (-not (Test-Path -LiteralPath (Join-Path $folder $file) -PathType Leaf)) { return $false }
    }
    return $true
}

function Install-Hadoop([string]$destination) {
    if (Test-Path -LiteralPath $destination) { throw "Incomplete Hadoop installation at $destination." }
    $release = Get-Archive "hadoop-$hadoopVersion.tar.gz" `
        "https://dlcdn.apache.org/hadoop/common/hadoop-$hadoopVersion/hadoop-$hadoopVersion.tar.gz" SHA512 `
        '04ab94496cc00c8b7a28d03f6308eff8d2a4e7f37a9da5e8e086e4d6fc990e7a94d661908f6a6136039536efb362614b8aecdef185b5fb8ed588f0b152c7aa16'
    $native = Get-Archive "hadoop-$hadoopVersion-win64.zip" `
        'https://github.com/zehelh/winutils/releases/download/hadoop-3.5.0/hadoop-3.5.0.zip' SHA256 `
        '8b1bbfd09568aa3a52449671486a131e06162433444f84f38c3ded221484a741'
    $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
    try {
        $distribution = (New-Item -ItemType Directory -Path (Join-Path $stage 'hadoop')).FullName
        $overlay = (New-Item -ItemType Directory -Path (Join-Path $stage 'native')).FullName
        $prefix = "hadoop-$hadoopVersion"
        Invoke-Checked tar.exe @('-xf', $release, '--strip-components', '1', '-C', $distribution,
            "$prefix/bin", "$prefix/libexec", "$prefix/etc", "$prefix/share/hadoop")
        Invoke-Checked tar.exe @('-xf', $native, '-C', $overlay)
        $winutils = @(Get-ChildItem -LiteralPath $overlay -Filter 'winutils.exe' -File -Recurse)
        if ($winutils.Count -ne 1) { throw 'Invalid Hadoop native archive.' }
        Get-ChildItem -LiteralPath $winutils[0].DirectoryName -File | Where-Object Extension -in '.dll', '.exe' | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $distribution 'bin')
        }
        if (-not (Test-HadoopFiles $distribution)) { throw 'Incomplete Hadoop distribution.' }
        Move-Item -LiteralPath $distribution -Destination $destination
    } finally {
        Remove-StagingDirectory $stage
    }
}

function Write-HadoopSite([string]$name, [System.Collections.IDictionary]$settings) {
    $path = Join-Path $env:HADOOP_CONF_DIR $name
    $writerSettings = [System.Xml.XmlWriterSettings]::new()
    $writerSettings.Indent = $true
    $writerSettings.Encoding = [System.Text.UTF8Encoding]::new($false)
    $writer = [System.Xml.XmlWriter]::Create("$path.new", $writerSettings)
    try {
        $writer.WriteStartElement('configuration')
        foreach ($entry in $settings.GetEnumerator()) {
            $writer.WriteStartElement('property')
            $writer.WriteElementString('name', $entry.Key)
            $writer.WriteElementString('value', $entry.Value)
            $writer.WriteEndElement()
        }
        $writer.WriteEndElement()
    } finally {
        $writer.Dispose()
    }
    [IO.File]::Move("$path.new", $path, $true)
}

function Write-ProjectHadoopConfig {
    $data = $hadoopData
    Write-HadoopSite 'core-site.xml' ([ordered]@{
        'fs.defaultFS' = 'hdfs://127.0.0.1:19000'
        'hadoop.tmp.dir' = $data.Replace('\', '/')
    })
    Write-HadoopSite 'hdfs-site.xml' ([ordered]@{
        'dfs.replication' = '1'
        'dfs.namenode.name.dir' = ([uri](Join-Path $data 'name')).AbsoluteUri
        'dfs.datanode.data.dir' = ([uri](Join-Path $data 'data')).AbsoluteUri
        'dfs.namenode.http-address' = '127.0.0.1:19870'
        'dfs.datanode.hostname' = '127.0.0.1'
        'dfs.datanode.address' = '127.0.0.1:19866'
        'dfs.datanode.http.address' = '127.0.0.1:19864'
        'dfs.datanode.ipc.address' = '127.0.0.1:19867'
    })
    Write-HadoopSite 'mapred-site.xml' ([ordered]@{
        'mapreduce.cluster.local.dir' = (Join-Path $data 'mapred/local').Replace('\', '/')
    })
    Write-HadoopSite 'yarn-site.xml' ([ordered]@{
        'yarn.resourcemanager.hostname' = '127.0.0.1'
        'yarn.nodemanager.hostname' = '127.0.0.1'
        'yarn.nodemanager.bind-host' = '127.0.0.1'
        'yarn.nodemanager.resource.memory-mb' = '4096'
        'yarn.nodemanager.aux-services' = 'mapreduce_shuffle'
        'yarn.nodemanager.env-whitelist' = 'JAVA_HOME,HADOOP_COMMON_HOME,HADOOP_HDFS_HOME,HADOOP_CONF_DIR,CLASSPATH_PREPEND_DISTCACHE,HADOOP_YARN_HOME,HADOOP_HOME,PATH,LANG,TZ,HADOOP_MAPRED_HOME,SystemRoot,ComSpec,TEMP,TMP'
    })
}

function Set-ProjectHadoop([bool]$install) {
    if ($managed) {
        $env:HADOOP_HOME = Join-Path $state "hadoop-$hadoopVersion"
        $env:HADOOP_CONF_DIR = Join-Path $env:HADOOP_HOME 'etc/hadoop'
        if ($install -and -not (Test-HadoopFiles $env:HADOOP_HOME)) { Install-Hadoop $env:HADOOP_HOME }
        if ($install) { Write-ProjectHadoopConfig }
    }
    if (-not $env:HADOOP_HOME -or -not (Test-HadoopFiles $env:HADOOP_HOME)) {
        throw 'Hadoop 3.5.0 for Windows is missing. Run .\dev.ps1 setup or set HADOOP_HOME.'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $env:HADOOP_CONF_DIR 'core-site.xml') -PathType Leaf)) {
        throw 'Hadoop configuration is missing. Run .\dev.ps1 setup.'
    }
    $env:HADOOP_LOG_DIR = $logs
    $env:SPARK_LOCAL_DIRS = $sparkLocal
    $env:YARN_LOG_DIR = $logs
    $env:HADOOP_COMMON_HOME = $env:HADOOP_HOME
    $env:HADOOP_HDFS_HOME = $env:HADOOP_HOME
    $env:HADOOP_YARN_HOME = $env:HADOOP_HOME
    $env:HADOOP_MAPRED_HOME = $env:HADOOP_HOME
    $classpath = @($env:HADOOP_CONF_DIR)
    foreach ($component in @('common', 'hdfs', 'yarn', 'mapreduce')) {
        $componentPath = Join-Path $env:HADOOP_HOME "share/hadoop/$component"
        $classpath += @($componentPath, (Join-Path $componentPath '*'), (Join-Path $componentPath 'lib/*'))
    }
    $env:BIGDATA_HADOOP_CLASSPATH = $classpath -join ';'
    $folders = @((Join-Path $env:HADOOP_HOME 'bin'), (Join-Path $env:JAVA_HOME 'bin')) + ($env:Path -split ';')
    $env:Path = ($folders | Select-Object -Unique) -join ';'
}

function Get-HadoopArguments([string]$main, [string[]]$arguments) {
    $bin = Join-Path $env:HADOOP_HOME 'bin'
    $classpath = $env:BIGDATA_HADOOP_CLASSPATH
    if ($main -in @($services.resourcemanager, $services.nodemanager)) {
        $timeline = Join-Path $env:HADOOP_HOME 'share/hadoop/yarn/timelineservice'
        $classpath = @((Join-Path $timeline 'lib/*'), $classpath, (Join-Path $timeline '*')) -join ';'
    }
    @('-Xmx512m', "-Dhadoop.home.dir=$env:HADOOP_HOME", "-Djava.library.path=$bin",
        "-Dhadoop.log.dir=$logs", "-Dyarn.log.dir=$logs", '-cp', $classpath, $main) + $arguments
}

function Invoke-Hadoop([string]$main, [string[]]$arguments, [int]$timeout = 0) {
    $java = Join-Path $env:JAVA_HOME 'bin/java.exe'
    $javaArguments = Get-HadoopArguments $main $arguments
    if (-not $timeout) {
        Invoke-Checked $java $javaArguments
        return
    }
    $start = [Diagnostics.ProcessStartInfo]::new($java)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $javaArguments) { $start.ArgumentList.Add($argument) }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $diagnostics = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($timeout * 1000)) {
            $process.Kill($true)
            throw "Hadoop $($main) $($arguments -join ' ') timed out."
        }
        if ($process.ExitCode -ne 0) {
            throw "Hadoop $($main) $($arguments -join ' ') exited with code $($process.ExitCode). $($diagnostics.Result.Trim())"
        }
        $output.Result -split '\r?\n'
    } finally {
        $process.Dispose()
    }
}

function Test-HadoopDaemon([string]$name) {
    $record = Join-Path $pidDir "$name.json"
    if (-not (Test-Path -LiteralPath $record -PathType Leaf)) { return $false }
    $saved = Get-Content -LiteralPath $record -Raw | ConvertFrom-Json
    $process = Get-Process -Id $saved.id -ErrorAction SilentlyContinue
    return ($process -and $process.ProcessName -eq 'java' -and
        $process.StartTime.ToUniversalTime().Ticks -eq [long]$saved.started)
}

function Test-SymbolicLinkPrivilege {
    return [bool](whoami.exe /priv | Select-String 'SeCreateSymbolicLinkPrivilege')
}

function Start-HadoopAsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'This administrator account lacks the Windows Create symbolic links user right required by YARN NodeManager.'
    }

    Write-Host 'YARN NodeManager needs the Windows Create symbolic links user right. Approve the Windows prompt to start Hadoop.'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', ('"' + $PSCommandPath + '"'), 'hadoop')
    $process = Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -Verb RunAs -ArgumentList $arguments `
        -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru
    try {
        $process.WaitForExit()
        if ($process.ExitCode -ne 0) { throw "Administrator Hadoop startup exited with code $($process.ExitCode). Check $logs." }
    } finally {
        $process.Dispose()
    }
    Write-Host 'HDFS and YARN are ready.'
}

function Start-HadoopDaemon([string]$name, [string]$main) {
    if (Test-HadoopDaemon $name) { return }
    if ($name -eq 'nodemanager' -and -not (Test-SymbolicLinkPrivilege)) {
        throw 'YARN NodeManager cannot start without the Windows Create symbolic links user right.'
    }
    $record = Join-Path $pidDir "$name.json"
    $arguments = (Get-HadoopArguments $main @()) | ForEach-Object { '"' + $_ + '"' }
    $process = Start-Process -FilePath (Join-Path $env:JAVA_HOME 'bin/java.exe') -ArgumentList $arguments `
        -WorkingDirectory (Split-Path -Parent $state) -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $logs "$name.log") -RedirectStandardError (Join-Path $logs "$name.err.log")
    $status = @{ id = $process.Id; started = [string]$process.StartTime.ToUniversalTime().Ticks }
    $status | ConvertTo-Json -Compress | Set-Content -LiteralPath "$record.new" -Encoding utf8
    [IO.File]::Move("$record.new", $record, $true)
}

function Get-ClusterStatus([bool]$hdfsOnly = $false) {
    $admin = 'org.apache.hadoop.hdfs.tools.DFSAdmin'
    $safeMode = Invoke-Hadoop $admin @('-safemode', 'get') 20 | Select-String 'Safe mode is OFF'
    $dataNodes = Invoke-Hadoop $admin @('-report', '-live') 20 | Select-String 'Live datanodes \([1-9][0-9]*\)'
    if (-not ($safeMode -and $dataNodes)) { throw 'HDFS is not ready. It needs safe mode OFF and a live DataNode.' }
    if (-not $hdfsOnly) {
        $nodes = Invoke-Hadoop 'org.apache.hadoop.yarn.client.cli.NodeCLI' @('-list', '-states', 'RUNNING') 20 |
            Select-String 'Total Nodes:\s*[1-9][0-9]*'
        if (-not $nodes) { throw 'YARN is not ready.' }
    }
    $safeMode.Line
    $dataNodes.Line
    if (-not $hdfsOnly) { $nodes.Line }
}

function Start-ProjectCluster([bool]$hdfsOnly) {
    if ($managed) {
        New-Item -ItemType Directory -Path $logs, $pidDir -Force | Out-Null
        $metadata = Join-Path $hadoopData 'name/current/VERSION'
        if (-not (Test-Path -LiteralPath $metadata)) {
            if (Test-Path -LiteralPath (Join-Path $hadoopData 'data/current')) {
                throw 'DataNode blocks exist without NameNode metadata. Restore the metadata before starting HDFS.'
            }
            $formatLog = Join-Path $logs 'namenode-format.log'
            try { Invoke-Hadoop $services.namenode @('-format', '-nonInteractive') *> $formatLog }
            catch { throw "NameNode initialization failed. See $formatLog." }
        }
        Start-HadoopDaemon 'namenode' $services.namenode
        Start-HadoopDaemon 'datanode' $services.datanode
        if (-not $hdfsOnly) {
            Start-HadoopDaemon 'resourcemanager' $services.resourcemanager
            Start-HadoopDaemon 'nodemanager' $services.nodemanager
        }
    }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        try { Get-ClusterStatus $hdfsOnly; return } catch { $failure = $_ }
        Start-Sleep -Seconds 3
    } while ($managed -and $timer.Elapsed.TotalSeconds -lt 120)
    throw "Cluster unavailable. $failure Check $logs."
}

function Find-Python312 {
    $launcher = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($launcher) {
        $path = & $launcher.Source -3.12 -c 'import sys; print(sys.executable)' 2>$null
        if ($LASTEXITCODE -eq 0) { return $path }
    }
    $uv = Get-Command uv.exe -ErrorAction SilentlyContinue
    if ($uv) {
        $path = & $uv.Source --no-cache python find --no-project --no-python-downloads 3.12 2>$null
        if ($LASTEXITCODE -eq 0) { return $path }
    }
    return (Install-PortableTool (Join-Path $state 'python-3.12.15') 'python-3.12.15-win-x64.tar.gz' `
        'https://github.com/astral-sh/python-build-standalone/releases/download/20261013/cpython-3.12.15%2B20261013-x86_64-pc-windows-msvc-install_only_stripped.tar.gz' `
        '7a2aef48e5ee569e310b29b32681debbc5d888e92790d85331a47736c6b06aad' 'python.exe' 1)
}

function Test-ProjectPackages {
    & $python -c 'from importlib.metadata import version; import sys; sys.exit(any(version(p.split("[")[0]) != v for p, v in (item.split("==") for item in sys.argv[1:])))' @packages 2>$null
    return $LASTEXITCODE -eq 0
}

function Check-ProjectPython {
    if (-not (Test-Path -LiteralPath $python -PathType Leaf)) { throw 'Run .\dev.ps1 python first.' }
    Invoke-Checked $python @('-c', 'import sys; sys.exit(sys.version_info[:2] != (3, 12))')
    Invoke-Checked $python @('--version')
}

function Install-ProjectPython {
    if (-not (Test-Path -LiteralPath $python -PathType Leaf)) {
        Invoke-Checked (Find-Python312) @('-m', 'venv', $venv)
    }
    Check-ProjectPython
    if (-not (Test-ProjectPackages)) {
        $requirements = $packages.Clone()
        & $python -c 'from importlib.metadata import version; import sys; sys.exit(version("pyspark") != sys.argv[1])' $pysparkVersion 2>$null
        if ($LASTEXITCODE -ne 0) {
            $sparkArchive = Get-Archive "pyspark-$pysparkVersion.tar.gz" `
                'https://files.pythonhosted.org/packages/46/b2/4e28aaffe28db4745ac5df3ee9115719c1b5da5cce4106bee99c82d1eb2c/pyspark-4.3.0.tar.gz' SHA256 `
                'e8c517948eff7088a7aa07449aa8eafa4a15a8d50319de2525a6fd26622476c6' -resume
            $requirements[0] = "pyspark[ml] @ $(([uri]$sparkArchive).AbsoluteUri)"
        }
        Invoke-Checked $python (@('-m', 'pip', '--disable-pip-version-check', 'install') + $requirements)
    }
    Invoke-Checked $python @('-m', 'pip', 'check')
    $kernel = @('-m', 'ipykernel', 'install', '--sys-prefix', '--name', 'bigdata-fac', '--display-name', 'Python 3.12 (bigdata_fac)')
    foreach ($name in @('PYTHONUTF8', 'IPYTHONDIR', 'HADOOP_LOG_DIR', 'SPARK_LOCAL_DIRS', 'JAVA_HOME', 'HADOOP_HOME', 'HADOOP_CONF_DIR', 'HADOOP_COMMON_HOME',
            'HADOOP_HDFS_HOME', 'HADOOP_YARN_HOME', 'HADOOP_MAPRED_HOME', 'BIGDATA_HADOOP_CLASSPATH', 'PATH')) {
        $value = [Environment]::GetEnvironmentVariable($name)
        if ($value) { $kernel += @('--env', $name, $value) }
    }
    Invoke-Checked $python $kernel
}

function Install-ProjectData {
    $data = (New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot 'data') -Force).FullName
    $flight = Join-Path $data '2018.csv'
    $flightHash = 'ae2bcf1fb4e6dfcc096c87f0ba0b1644ae7ed087ec3e9305854b834e1776acbc'
    if (-not (Test-Path -LiteralPath $flight -PathType Leaf)) {
        $zip = Join-Path $data '2018.csv.zip'
        if (Test-Path -LiteralPath $zip -PathType Leaf) {
            Write-Host 'Extracting 2018.csv.zip'
            Expand-Archive -LiteralPath $zip -DestinationPath $data -Force
        }
    }
    if (-not (Test-Path -LiteralPath $flight -PathType Leaf)) {
        throw "Missing $flight. Download 2018.csv from https://www.kaggle.com/datasets/yuanyuwendymu/airline-delay-and-cancellation-data-2009-2018?select=2018.csv and place it in the data folder."
    }
    if ((Get-FileHash -LiteralPath $flight -Algorithm SHA256).Hash -ne $flightHash) {
        throw "Checksum mismatch for $flight."
    }
    $lookups = @(
        @{
            Name = 'L_AIRPORT.csv'
            Url = 'https://www.transtats.bts.gov/Download_Lookup.asp?Y11x72=Y_NVecbeg'
            Sha = '6af6a9a3c74ac810a680f8810bee27da837b125790dc5c7aab701c1b927b2b3a'
        }
        @{
            Name = 'L_UNIQUE_CARRIERS.csv'
            Url = 'https://www.transtats.bts.gov/Download_Lookup.asp?Y11x72=Y_haVdhR_PNeeVRef'
            Sha = 'df81c49b813e1483430b86ab4e3ed81de6893164b6272987b759ac7c5147c8cb'
        }
    )
    foreach ($item in $lookups) {
        $destination = Join-Path $data $item.Name
        if (Test-Path -LiteralPath $destination -PathType Leaf) {
            if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $item.Sha) {
                throw "Checksum mismatch for $destination."
            }
            continue
        }
        $archive = Get-Archive $item.Name $item.Url SHA256 $item.Sha
        Copy-Item -LiteralPath $archive -Destination $destination
    }
    Write-Host 'Local 2018 inputs are ready.'
}

Push-Location -LiteralPath $PSScriptRoot
try {
    $env:PYTHONUTF8 = '1'
    $env:IPYTHONDIR = $ipythonDir
    $env:JUPYTER_RUNTIME_DIR = $jupyterDir
    $env:MPLCONFIGDIR = $matplotlibDir
    $env:PYTHONDONTWRITEBYTECODE = '1'
    $env:RUFF_CACHE_DIR = $ruffCacheDir
    if ($Action -eq 'stop') {
        if ($managed) {
            foreach ($name in @('nodemanager', 'resourcemanager', 'datanode', 'namenode')) {
                if (Test-HadoopDaemon $name) {
                    $record = Get-Content -LiteralPath (Join-Path $pidDir "$name.json") -Raw | ConvertFrom-Json
                    Stop-Process -Id $record.id
                    Wait-Process -Id $record.id -Timeout 15 -ErrorAction SilentlyContinue
                }
            }
        }
        return
    }
    if ($Action -eq 'doctor') {
        Set-ProjectJava $false
        Set-ProjectHadoop $false
        Check-ProjectPython
        if (-not (Test-ProjectPackages)) { throw 'Unexpected package versions. Run .\dev.ps1 setup.' }
        Invoke-Checked $python @('-m', 'pip', 'check')
        Invoke-Checked (Join-Path $env:JAVA_HOME 'bin/java.exe') @('-version')
        $version = Invoke-Hadoop 'org.apache.hadoop.util.VersionInfo' @() | Select-Object -First 1
        if ($version -ne "Hadoop $hadoopVersion") { throw "Expected Hadoop $hadoopVersion. Found $version." }
        $version
        $config = 'org.apache.hadoop.hdfs.tools.GetConf'
        $uri = Invoke-Hadoop $config @('-confKey', 'fs.defaultFS')
        $replicas = Invoke-Hadoop $config @('-confKey', 'dfs.replication')
        if ($uri -notlike 'hdfs://*' -or $replicas -ne '1') { throw 'Expected HDFS with one replica.' }
        Write-Host "HDFS $uri, replication $replicas"
        Get-ClusterStatus $true
        return
    }

    if ($Action -eq 'test') {
        Check-ProjectPython
        Invoke-Checked $python @('-m', 'ruff', 'check', 'scripts', 'notebooks', 'tests')
        Invoke-Checked $python @('-m', 'ruff', 'format', '--check', 'scripts', 'notebooks', 'tests')
        Invoke-Checked $python @('-m', 'pytest', '-p', 'no:cacheprovider', 'tests')
        return
    }

    if ($managed -and $Action -eq 'hadoop' -and
        -not (Test-HadoopDaemon 'nodemanager') -and -not (Test-SymbolicLinkPrivilege)) {
        Start-HadoopAsAdministrator
        return
    }

    New-Item -ItemType Directory -Path $state -Force | Out-Null
    if ((Get-Item -LiteralPath $state).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw '.dev must be a directory inside the checkout.'
    }
    $lock = [IO.File]::Open((Join-Path $state 'setup.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        if ($Action -ne 'python') {
            Set-ProjectJava $true
            Set-ProjectHadoop $true
        } elseif ($env:HADOOP_CONF_DIR -or (Test-Path -LiteralPath (Join-Path $state "hadoop-$hadoopVersion/etc/hadoop/core-site.xml"))) {
            Set-ProjectJava $false
            Set-ProjectHadoop $false
        }
        if ($Action -notin @('hdfs', 'hadoop')) { Install-ProjectPython }
        if ($Action -in @('setup', 'run')) { Install-ProjectData }
        if ($Action -ne 'python') { Start-ProjectCluster ($Action -ne 'hadoop') }
    } finally {
        $lock.Dispose()
    }

    if ($Action -eq 'setup') {
        Write-Host 'Setup complete. Open notebook 1 and select the Python 3.12 (bigdata_fac) kernel.'
    } elseif ($Action -eq 'run') {
        $runId = [DateTime]::UtcNow.ToString("yyyyMMdd'T'HHmmss") + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        $runDir = (New-Item -ItemType Directory -Path (Join-Path $runtime $runId)).FullName
        $previousRun = $env:BIGDATA_RUN_DIR
        try {
            $env:BIGDATA_RUN_DIR = $runDir
            $runNotebooks = @'
import os
from pathlib import Path

import nbformat
from nbclient import NotebookClient

run_dir = Path(os.environ["BIGDATA_RUN_DIR"])
names = (
    "01_data_ingestion.ipynb",
    "02_data_processing_eda.ipynb",
    "03_performance_benchmark.ipynb",
    "04_machine_learning.ipynb",
)
print(f"Run directory: {run_dir}", flush=True)
for name in names:
    print(f"Running {name}", flush=True)
    notebook = nbformat.read(Path("notebooks") / name, as_version=4)
    for cell in notebook.cells:
        if cell.cell_type == "code":
            cell.outputs = []
            cell.execution_count = None

    def log_cell(cell, cell_index, **_):
        if cell.cell_type == "code":
            print(f"  Cell {cell_index + 1}", flush=True)

    def log_outputs(cell, **_):
        for output in cell.get("outputs", []):
            if output.output_type == "stream":
                print(output.text, end="", flush=True)

    try:
        NotebookClient(
            notebook, kernel_name="bigdata-fac", timeout=3600,
            on_cell_start=log_cell, on_cell_executed=log_outputs,
        ).execute(cwd=str(Path.cwd()))
    finally:
        nbformat.write(notebook, run_dir / name)
    print(f"Completed {name}", flush=True)
'@
            $runNotebooks | & $python -u - 2>&1 | Tee-Object -FilePath (Join-Path $runDir 'terminal.log')
            if ($LASTEXITCODE -ne 0) { throw "Notebook run failed. See $runDir." }
        } finally {
            $env:BIGDATA_RUN_DIR = $previousRun
        }
    } elseif ($Action -in @('1', '2', '3', '4')) {
        $singleNotebooks = @{
            '1' = '01_data_ingestion.ipynb'
            '2' = '02_data_processing_eda.ipynb'
            '3' = '03_performance_benchmark.ipynb'
            '4' = '04_machine_learning.ipynb'
        }
        $name = $singleNotebooks[$Action]
        Write-Host "Running notebooks/$name"
        $runOneNotebook = @'
import sys
from pathlib import Path

import nbformat
from nbclient import NotebookClient

path = Path("notebooks") / sys.argv[1]
notebook = nbformat.read(path, as_version=4)
for cell in notebook.cells:
    if cell.cell_type == "code":
        cell.outputs = []
        cell.execution_count = None

def log_cell(cell, cell_index, **_):
    if cell.cell_type == "code":
        print(f"  Cell {cell_index + 1}", flush=True)

def log_outputs(cell, **_):
    for output in cell.get("outputs", []):
        if output.output_type == "stream":
            print(output.text, end="", flush=True)

NotebookClient(
    notebook, kernel_name="bigdata-fac", timeout=3600,
    on_cell_start=log_cell, on_cell_executed=log_outputs,
).execute(cwd=str(Path.cwd()))
nbformat.write(notebook, path)
print(f"Completed notebooks/{sys.argv[1]}", flush=True)
'@
        $logName = "notebook-$Action-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
        $runOneNotebook | & $python -u - $name 2>&1 | Tee-Object -FilePath (Join-Path $logs $logName)
        if ($LASTEXITCODE -ne 0) { throw "Notebook $name failed. See the terminal output above." }
    }
} finally {
    Pop-Location
}
