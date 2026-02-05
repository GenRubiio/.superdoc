#===============================================================================
# SuperDoc - Sistema de Documentación Automática (PowerShell Version)
# Versión: 1.0.0
# 
# Este script es el punto de entrada principal para Windows PowerShell.
#===============================================================================

param(
    [Parameter(Position=0)]
    [string]$Command = "run",
    
    [Parameter(Position=1)]
    [string]$Arg1 = "",

    [Parameter(Position=2, ValueFromRemainingArguments=$true)]
    [string[]]$ArgRest = @()
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigFile = Join-Path $ScriptDir "config.json"
$TasksFile = Join-Path $ScriptDir "tasks.json"
$StateFile = Join-Path $ScriptDir "state.json"
$LockFile = Join-Path $ScriptDir ".superdoc.lock"

#===============================================================================
# Funciones de utilidad
#===============================================================================

function Write-Info { param($msg) [Console]::Error.WriteLine("[INFO] $msg") }
function Write-Success { param($msg) [Console]::Error.WriteLine("[OK] $msg") }
function Write-Warn { param($msg) [Console]::Error.WriteLine("[WARN] $msg") }
function Write-Err { param($msg) [Console]::Error.WriteLine("[ERROR] $msg") }
function Write-Task { param($msg) [Console]::Error.WriteLine("[TASK] $msg") }

function Load-Config {
    if (-not (Test-Path $ConfigFile)) {
        Write-Err "Config file not found: $ConfigFile"
        exit 1
    }
    
    $script:Config = Get-Content $ConfigFile | ConvertFrom-Json
    $script:Language = $Config.language
    $script:ProjectRoot = Join-Path $ScriptDir $Config.project_root | Resolve-Path
    $script:OutputDir = Join-Path $ScriptDir ($Config.output_dir -replace '^\.\/', '')

    $script:TaskMode = $Config.task_mode
    if (-not $TaskMode) { $script:TaskMode = "auto" }

    $script:AutoCompleteScaffold = $Config.auto_complete_scaffold
    if ($null -eq $AutoCompleteScaffold) { $script:AutoCompleteScaffold = $true }

    $script:ExportDocxFilename = "documentation.docx"
    $script:ExportCombinedMarkdown = "_combined.md"
    $script:ExportToc = $true
    if ($Config.export) {
        if ($Config.export.docx_filename) { $script:ExportDocxFilename = $Config.export.docx_filename }
        if ($Config.export.combined_markdown) { $script:ExportCombinedMarkdown = $Config.export.combined_markdown }
        if ($null -ne $Config.export.toc) { $script:ExportToc = [bool]$Config.export.toc }
    }
    
    Write-Info "Language: $Language"
    Write-Info "Project root: $ProjectRoot"
    Write-Info "Output dir: $OutputDir"
    Write-Info "Task mode: $TaskMode"
}

function Load-I18n {
    $i18nFile = Join-Path $ScriptDir "i18n\$Language.json"
    if (-not (Test-Path $i18nFile)) {
        Write-Warn "i18n file not found for '$Language', falling back to 'en'"
        $i18nFile = Join-Path $ScriptDir "i18n\en.json"
    }
    $script:I18n = Get-Content $i18nFile | ConvertFrom-Json
}

function Get-Translation {
    param([string]$key)
    $parts = $key -split '\.'
    $value = $I18n
    foreach ($part in $parts) {
        $value = $value.$part
    }
    return $value
}

#===============================================================================
# Detección de tecnologías
#===============================================================================

function Detect-Technologies {
    Write-Info (Get-Translation "tech.detecting")
    
    $techFile = Join-Path $OutputDir "technologies.json"
    
    $languages = @()
    $frameworks = @()
    $databases = @()
    $tools = @()
    $packageManagers = @()
    
    # Detectar lenguajes
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "*.js" -ErrorAction SilentlyContinue | Select-Object -First 1) { $languages += "JavaScript" }
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "*.ts" -ErrorAction SilentlyContinue | Select-Object -First 1) { $languages += "TypeScript" }
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "*.php" -ErrorAction SilentlyContinue | Select-Object -First 1) { $languages += "PHP" }
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "*.vue" -ErrorAction SilentlyContinue | Select-Object -First 1) { $languages += "Vue" }
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "*.py" -ErrorAction SilentlyContinue | Select-Object -First 1) { $languages += "Python" }
    
    # Detectar frameworks
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "artisan" -ErrorAction SilentlyContinue | Select-Object -First 1) {
        $frameworks += @{name="Laravel"; type="backend"; language="PHP"}
    }
    
    $packageJsonFiles = Get-ChildItem -Path $ProjectRoot -Recurse -Filter "package.json" -ErrorAction SilentlyContinue
    foreach ($pj in $packageJsonFiles) {
        $content = Get-Content $pj.FullName -Raw -ErrorAction SilentlyContinue
        if ($content -match '"vue"') { $frameworks += @{name="Vue.js"; type="frontend"; language="JavaScript"} }
        if ($content -match '"phaser"') { $frameworks += @{name="Phaser"; type="game-engine"; language="JavaScript"} }
        if ($content -match '"express"') { $frameworks += @{name="Express.js"; type="backend"; language="JavaScript"} }
        if ($content -match '"socket\.io"') { $frameworks += @{name="Socket.io"; type="realtime"; language="JavaScript"} }
        if ($content -match '"electron"') { $frameworks += @{name="Electron"; type="desktop"; language="JavaScript"} }
    }
    
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "vite.config.*" -ErrorAction SilentlyContinue | Select-Object -First 1) {
        $frameworks += @{name="Vite"; type="build-tool"; language="JavaScript"}
    }
    
    # Detectar bases de datos
    $envFiles = Get-ChildItem -Path $ProjectRoot -Recurse -Filter ".env*" -ErrorAction SilentlyContinue
    foreach ($env in $envFiles) {
        $content = Get-Content $env.FullName -Raw -ErrorAction SilentlyContinue
        if ($content -match 'mysql|mariadb') { $databases += "MySQL/MariaDB" }
        if ($content -match 'redis') { $databases += "Redis" }
    }
    
    # Detectar herramientas
    if (Test-Path (Join-Path $ProjectRoot "docker-compose.yml")) { $tools += "Docker" }
    if (Test-Path (Join-Path $ProjectRoot ".git")) { $tools += "Git" }
    
    # Detectar package managers
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "package-lock.json" -ErrorAction SilentlyContinue | Select-Object -First 1) { $packageManagers += "npm" }
    if (Get-ChildItem -Path $ProjectRoot -Recurse -Filter "composer.json" -ErrorAction SilentlyContinue | Select-Object -First 1) { $packageManagers += "Composer" }
    
    # Eliminar duplicados
    $frameworks = $frameworks | Sort-Object -Property name -Unique
    $databases = $databases | Select-Object -Unique
    
    $result = @{
        detected_at = (Get-Date -Format "o")
        languages = $languages
        frameworks = $frameworks
        databases = $databases
        tools = $tools
        package_managers = $packageManagers
    }
    
    if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
    $result | ConvertTo-Json -Depth 10 | Set-Content -Encoding utf8 $techFile
    
    Write-Success "Technologies detected and saved to: $techFile"
}

#===============================================================================
# Escaneo de carpetas
#===============================================================================

function Scan-Folders {
    Write-Info (Get-Translation "scan.scanning")
    
    $excludeDirs = @()
    if ($Config.exclude_dirs) { $excludeDirs = $Config.exclude_dirs }

    $excludeFiles = @()
    if ($Config.exclude_files) { $excludeFiles = $Config.exclude_files }

    $script:taskId = 0
    $tasks = New-Object System.Collections.Generic.List[object]

    function Test-ExcludedDir {
        param([string]$name)
        foreach ($pattern in $excludeDirs) {
            if ($name -like $pattern) { return $true }
        }
        return $false
    }

    function Test-ExcludedFile {
        param([string]$name)
        foreach ($pattern in $excludeFiles) {
            if ($name -like $pattern) { return $true }
        }
        return $false
    }

    function Add-Task {
        param($type, $path, $priority, $description)
        $script:taskId++

        $relativePath = $path.Replace($ProjectRoot.Path, "").TrimStart('\\', '/')
        if ([string]::IsNullOrWhiteSpace($relativePath)) { $relativePath = "." }

        $now = (Get-Date -Format "o")

        return [pscustomobject]@{
            id = "task_$($script:taskId)"
            type = $type
            path = $path
            relative_path = $relativePath
            priority = [int]$priority
            description = $description
            status = "pending"
            attempts = 0
            last_error = $null
            output_file = $null
            prompt_file = $null
            analysis_file = $null
            claimed_by = $null
            claimed_at = $null
            created_at = $now
            scaffolded_at = $null
            started_at = $null
            completed_at = $null
            failed_at = $null
            updated_at = $now
        }
    }

    function Scan-ImportantFiles {
        param([string]$folderPath, [int]$priority)

        $importantFiles = @("package.json", "composer.json", "README.md", "index.js", "index.ts", "main.js", "main.ts", "app.js", "app.ts", "routes.js", "routes.php", "web.php", "api.php")
        foreach ($fileName in $importantFiles) {
            if (Test-ExcludedFile $fileName) { continue }
            $filePath = Join-Path $folderPath $fileName
            if (Test-Path $filePath) {
                [void]$tasks.Add((Add-Task "file" $filePath $priority "Document important file: $fileName"))
            }
        }
    }

    function Scan-Subdirectories {
        param([string]$parentDir, [int]$currentDepth, [int]$maxDepth, [int]$basePriority)

        if ($currentDepth -ge $maxDepth) { return }

        $subDirs = Get-ChildItem -Path $parentDir -Directory -ErrorAction SilentlyContinue
        foreach ($subDir in $subDirs) {
            if (Test-ExcludedDir $subDir.Name) { continue }
            $priority = [Math]::Min($basePriority + $currentDepth, 10)
            [void]$tasks.Add((Add-Task "folder" $subDir.FullName $priority "Document subfolder: $($subDir.Name)"))
            Scan-ImportantFiles -folderPath $subDir.FullName -priority $priority
            Scan-Subdirectories -parentDir $subDir.FullName -currentDepth ($currentDepth + 1) -maxDepth $maxDepth -basePriority $basePriority
        }
    }
    
    # Tarea overview
    [void]$tasks.Add((Add-Task "overview" $ProjectRoot.Path 1 "Generate project overview"))
    
    # Escanear carpetas principales
    $mainDirs = Get-ChildItem -Path $ProjectRoot -Directory -ErrorAction SilentlyContinue
    foreach ($dir in $mainDirs) {
        if (Test-ExcludedDir $dir.Name) {
            Write-Warn "Excluded: $($dir.Name)"
            continue
        }
        
        [void]$tasks.Add((Add-Task "folder" $dir.FullName 2 "Document folder: $($dir.Name)"))
        Scan-ImportantFiles -folderPath $dir.FullName -priority 2
        Scan-Subdirectories -parentDir $dir.FullName -currentDepth 0 -maxDepth 5 -basePriority 3
    }
    
    # Archivos importantes en raíz
    $importantFiles = @("README.md", "docker-compose.yml", "docker-compose.yaml", "Dockerfile", "package.json", "composer.json", ".gitignore")
    foreach ($fileName in $importantFiles) {
        if (Test-ExcludedFile $fileName) { continue }
        $filePath = Join-Path $ProjectRoot $fileName
        if (Test-Path $filePath) {
            [void]$tasks.Add((Add-Task "file" $filePath 2 "Document root file: $fileName"))
        }
    }
    
    $result = [pscustomobject]@{
        created_at = (Get-Date -Format "o")
        tasks = $tasks
    }
    
    $result | ConvertTo-Json -Depth 20 | Set-Content -Encoding utf8 $TasksFile
    
    Write-Success "Scan complete. Total tasks: $($tasks.Count)"
}

#===============================================================================
# Procesamiento de tareas
#===============================================================================

function Process-Tasks {
    Write-Info (Get-Translation "docs.generating")
    
    if (-not (Test-Path $TasksFile)) {
        Write-Err "Tasks file not found. Run scan first."
        return
    }

    if ($TaskMode -eq "agent") {
        Scaffold-PendingTasks
        Write-Success "Scaffold complete. Use 'claim' to get tasks for your agent."
        return
    }

    while ($true) {
        $tasksData = Read-TasksData
        $task = Get-NextTaskByStatus $tasksData "pending"

        if (-not $task) {
            Write-Success (Get-Translation "system.finished")
            break
        }

        Write-Task "Processing: $($task.path)"

        Increment-TaskAttempts $task
        Mark-TaskStatus $task "in_progress"
        Write-TasksData $tasksData

        try {
            $result = $null
            switch ($task.type) {
                "folder" { $result = Document-Folder $task.path }
                "file" { $result = Document-File $task.path }
                "overview" { $result = Generate-Overview }
                default { throw "Unknown task type: $($task.type)" }
            }

            if ($null -ne $result) {
                Update-TaskFields $task @{ output_file = $result.output_file; prompt_file = $result.prompt_file; analysis_file = $result.analysis_file }
            }

            Mark-TaskStatus $task "completed"
        }
        catch {
            $msg = "Task failed: $($_.Exception.Message)"
            Write-Err $msg
            Set-TaskError $task $msg
            Mark-TaskStatus $task "failed"
        }

        Write-TasksData $tasksData
        Update-State $tasksData
        Start-Sleep -Milliseconds 100
    }
}

function Document-Folder {
    param([string]$folderPath)
    
    $relativePath = $folderPath.Replace($ProjectRoot.Path, "").TrimStart('\', '/')
    $docPath = Join-Path $OutputDir "folders\$relativePath"
    
    if (-not (Test-Path $docPath)) { New-Item -ItemType Directory -Path $docPath -Force | Out-Null }
    
    $folderName = Split-Path $folderPath -Leaf
    $files = Get-ChildItem -Path $folderPath -File -ErrorAction SilentlyContinue | Select-Object -First 50
    $dirs = Get-ChildItem -Path $folderPath -Directory -ErrorAction SilentlyContinue | Select-Object -First 50

    $outputFile = Join-Path $docPath "README.md"
    $analysisFile = Join-Path $docPath "_analysis.json"
    $promptFile = Join-Path $docPath "_prompt.md"
    
    $analysis = @{
        path = $folderPath
        name = $folderName
        file_count = $files.Count
        dir_count = $dirs.Count
        files = $files.Name
        subdirectories = $dirs.Name
        analyzed_at = (Get-Date -Format "o")
    }

    $analysisJson = $analysis | ConvertTo-Json -Depth 10
    $analysisJson | Set-Content -Encoding utf8 $analysisFile

    $promptText = Get-Translation "prompts.analyze_folder"
    $prompt = @"
# Documentation Task

$promptText

## Folder Information
- **Path**: $folderPath
- **Name**: $folderName

## Analysis Data
```json
$analysisJson
```

## Output Language
Generate documentation in: **$Language**
"@

    $prompt | Set-Content -Encoding utf8 $promptFile
    
    # Generar README básico
    $readme = @"
# Documentación: $folderName

> Última actualización: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")

## Descripción

_Pendiente de documentación detallada._

## Estructura

- **Archivos**: $($files.Count)
- **Subdirectorios**: $($dirs.Count)

## Archivos

$($files.Name | ForEach-Object { "- ``$_``" } | Out-String)

## Subdirectorios

$($dirs.Name | ForEach-Object { "- 📁 ``$_/``" } | Out-String)

---
_Generado por SuperDoc_
"@
    
    $readme | Set-Content -Encoding utf8 $outputFile
    Write-Success "Documented: $relativePath"

    return [pscustomobject]@{
        output_file = $outputFile
        prompt_file = $promptFile
        analysis_file = $analysisFile
    }
}

function Document-File {
    param([string]$filePath)
    
    $relativePath = $filePath.Replace($ProjectRoot.Path, "").TrimStart('\', '/')
    $dirPath = Split-Path $relativePath
    $fileName = Split-Path $filePath -Leaf

    $baseName = $fileName
    if ($fileName.StartsWith(".")) {
        $lastDot = $fileName.LastIndexOf(".")
        if ($lastDot -gt 0) {
            $baseName = $fileName.Substring(0, $lastDot)
        }
    }
    else {
        $lastDot = $fileName.LastIndexOf(".")
        if ($lastDot -gt 0) {
            $baseName = $fileName.Substring(0, $lastDot)
        }
    }
    
    $docPath = Join-Path $OutputDir "files\$dirPath"
    if (-not (Test-Path $docPath)) { New-Item -ItemType Directory -Path $docPath -Force | Out-Null }
    
    $fileInfo = Get-Item $filePath
    $lineCount = (Get-Content $filePath -ErrorAction SilentlyContinue | Measure-Object -Line).Lines

    $outputFile = Join-Path $docPath "$baseName.md"
    $analysisFile = Join-Path $docPath "${baseName}_analysis.json"
    $promptFile = Join-Path $docPath "${baseName}_prompt.md"

    $analysis = [pscustomobject]@{
        path = $filePath
        name = $fileName
        extension = ($fileInfo.Extension -replace '^\.', '')
        size_bytes = $fileInfo.Length
        line_count = $lineCount
        analyzed_at = (Get-Date -Format "o")
    }

    $analysisJson = $analysis | ConvertTo-Json -Depth 10
    $analysisJson | Set-Content -Encoding utf8 $analysisFile

    $promptText = Get-Translation "prompts.analyze_file"
    $filePreview = (Get-Content $filePath -TotalCount 100 -ErrorAction SilentlyContinue) -join "`n"
    $prompt = @"
# Documentation Task

$promptText

## File Information
- **Path**: $filePath
- **Name**: $fileName

## Analysis Data
```json
$analysisJson
```

## File Preview (first 100 lines)
```
$filePreview
```

## Output Language
Generate documentation in: **$Language**
"@

    $prompt | Set-Content -Encoding utf8 $promptFile
    
    $doc = @"
# Documentación: $fileName

> Última actualización: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")

## Información

| Propiedad | Valor |
|-----------|-------|
| **Tamaño** | $($fileInfo.Length) bytes |
| **Líneas** | $lineCount |
| **Extensión** | $($fileInfo.Extension) |

## Descripción

_Pendiente de documentación detallada._

---
_Generado por SuperDoc_
"@
    
    $doc | Set-Content -Encoding utf8 $outputFile
    Write-Success "Documented: $relativePath"

    return [pscustomobject]@{
        output_file = $outputFile
        prompt_file = $promptFile
        analysis_file = $analysisFile
    }
}

function Generate-Overview {
    $outputFile = Join-Path $OutputDir "README.md"
    $analysisFile = Join-Path $OutputDir "_overview_analysis.json"
    $promptFile = Join-Path $OutputDir "_overview_prompt.md"
    $techFile = Join-Path $OutputDir "technologies.json"

    $analysis = [pscustomobject]@{
        project_root = $ProjectRoot.Path
        output_file = $outputFile
        tech_file = $techFile
        language = $Language
        generated_at = (Get-Date -Format "o")
    }

    $analysisJson = $analysis | ConvertTo-Json -Depth 10
    $analysisJson | Set-Content -Encoding utf8 $analysisFile

    $prompt = @"
# Documentation Task

Generate a complete project overview in **$Language**.

## Project Root
`$($ProjectRoot.Path)`

## Technologies File
`$techFile`

## Analysis Data
```json
$analysisJson
```

## Output File
`$outputFile`
"@

    $prompt | Set-Content -Encoding utf8 $promptFile

    $readme = @"
# Documentación del Proyecto

> Última actualización: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")

## Descripción

Documentación generada automáticamente por SuperDoc.

## Tecnologías

Ver [technologies.json](./technologies.json)

## Estructura

- [📁 Carpetas](./folders/)
- [📄 Archivos](./files/)

---
_Generado por SuperDoc v1.0.0_
"@
    
    $readme | Set-Content -Encoding utf8 $outputFile
    Write-Success "Overview generated"

    return [pscustomobject]@{
        output_file = $outputFile
        prompt_file = $promptFile
        analysis_file = $analysisFile
    }
}

function Require-TasksFile {
    if (-not (Test-Path $TasksFile)) {
        Write-Err "Tasks file not found. Run scan first."
        throw "Tasks file not found"
    }
}

function Read-TasksData {
    Require-TasksFile
    return (Get-Content -Raw $TasksFile | ConvertFrom-Json)
}

function Write-TasksData {
    param([Parameter(Mandatory=$true)]$tasksData)
    $tasksData | ConvertTo-Json -Depth 30 | Set-Content -Encoding utf8 $TasksFile
}

function Get-NextTaskByStatus {
    param($tasksData, [string]$status)
    if (-not $tasksData -or -not $tasksData.tasks) { return $null }
    return ($tasksData.tasks | Where-Object { $_.status -eq $status } | Sort-Object priority | Select-Object -First 1)
}

function Get-TaskById {
    param($tasksData, [string]$taskId)
    if (-not $tasksData -or -not $tasksData.tasks) { return $null }
    return ($tasksData.tasks | Where-Object { $_.id -eq $taskId } | Select-Object -First 1)
}

function Update-TaskFields {
    param($task, [hashtable]$fields)
    foreach ($key in $fields.Keys) {
        $task | Add-Member -NotePropertyName $key -NotePropertyValue $fields[$key] -Force
    }
}

function Mark-TaskStatus {
    param($task, [string]$status)
    $now = (Get-Date -Format "o")

    $task | Add-Member -NotePropertyName "status" -NotePropertyValue $status -Force
    $task | Add-Member -NotePropertyName "updated_at" -NotePropertyValue $now -Force

    switch ($status) {
        "scaffolded" { $task | Add-Member -NotePropertyName "scaffolded_at" -NotePropertyValue $now -Force }
        "in_progress" { $task | Add-Member -NotePropertyName "started_at" -NotePropertyValue $now -Force }
        "completed" { $task | Add-Member -NotePropertyName "completed_at" -NotePropertyValue $now -Force }
        "failed" { $task | Add-Member -NotePropertyName "failed_at" -NotePropertyValue $now -Force }
        default { }
    }
}

function Set-TaskError {
    param($task, [string]$message)
    $task | Add-Member -NotePropertyName "last_error" -NotePropertyValue $message -Force
    $task | Add-Member -NotePropertyName "updated_at" -NotePropertyValue (Get-Date -Format "o") -Force
}

function Increment-TaskAttempts {
    param($task)
    $current = 0
    if ($null -ne $task.attempts) { $current = [int]$task.attempts }
    $task | Add-Member -NotePropertyName "attempts" -NotePropertyValue ($current + 1) -Force
    $task | Add-Member -NotePropertyName "updated_at" -NotePropertyValue (Get-Date -Format "o") -Force
}

function Update-State {
    param($tasksData)

    $total = 0
    $completed = 0
    if ($tasksData -and $tasksData.tasks) {
        $total = $tasksData.tasks.Count
        $completed = ($tasksData.tasks | Where-Object { $_.status -eq "completed" }).Count
    }

    $now = (Get-Date -Format "o")

    $state = $null
    if (Test-Path $StateFile) {
        $state = Get-Content -Raw $StateFile | ConvertFrom-Json
    }
    else {
        $state = [pscustomobject]@{phase="init"; last_run=$null; total_tasks=0; completed_tasks=0}
    }

    $state.last_run = $now
    $state.total_tasks = $total
    $state.completed_tasks = $completed
    $state | ConvertTo-Json -Depth 10 | Set-Content -Encoding utf8 $StateFile

    Write-Info "Progress: $completed / $total tasks completed"
}

function Scan-TasksIfMissing {
    if (Test-Path $TasksFile) {
        Write-Info "Tasks file exists, skipping scan: $TasksFile"
        return
    }
    Scan-Folders
    try {
        Update-State (Read-TasksData)
    }
    catch {
    }
}

function Scaffold-Task {
    param($task)

    try {
        $result = $null
        switch ($task.type) {
            "folder" { $result = Document-Folder $task.path }
            "file" { $result = Document-File $task.path }
            "overview" { $result = Generate-Overview }
            default { throw "Unknown task type: $($task.type)" }
        }

        if ($null -ne $result) {
            Update-TaskFields $task @{ output_file = $result.output_file; prompt_file = $result.prompt_file; analysis_file = $result.analysis_file }
        }

        Mark-TaskStatus $task "scaffolded"
        return $true
    }
    catch {
        $msg = "Scaffold failed: $($_.Exception.Message)"
        Write-Err $msg
        Set-TaskError $task $msg
        Mark-TaskStatus $task "failed"
        return $false
    }
}

function Scaffold-PendingTasks {
    Require-TasksFile
    $tasksData = Read-TasksData

    while ($true) {
        $task = Get-NextTaskByStatus $tasksData "pending"
        if (-not $task) { break }

        Write-Task "Scaffolding: $($task.path)"

        if (Scaffold-Task $task) {
            if ($AutoCompleteScaffold) {
                Mark-TaskStatus $task "completed"
            }
        }

        Write-TasksData $tasksData
        Update-State $tasksData
        Start-Sleep -Milliseconds 100
    }

    Update-State $tasksData
}

function Claim-NextTask {
    param([string]$agentId)

    if (-not $agentId) { $agentId = $env:COMPUTERNAME }
    if (-not $agentId) { $agentId = "agent" }

    Require-TasksFile
    $tasksData = Read-TasksData

    $task = Get-NextTaskByStatus $tasksData "scaffolded"
    $needsScaffold = $false

    if (-not $task) {
        $task = Get-NextTaskByStatus $tasksData "pending"
        $needsScaffold = $true
    }

    if (-not $task) { return $null }

    if ($needsScaffold) {
        if (-not (Scaffold-Task $task)) {
            Write-TasksData $tasksData
            Update-State $tasksData
            return $null
        }
    }

    Increment-TaskAttempts $task
    $now = (Get-Date -Format "o")
    Update-TaskFields $task @{ claimed_by = $agentId; claimed_at = $now }
    Mark-TaskStatus $task "in_progress"

    Write-TasksData $tasksData
    Update-State $tasksData
    return $task
}

function Complete-Task {
    param([string]$taskId)
    if (-not $taskId) {
        Write-Err "Task id is required"
        return
    }

    $tasksData = Read-TasksData
    $task = Get-TaskById $tasksData $taskId
    if (-not $task) {
        Write-Err "Task not found: $taskId"
        return
    }

    Mark-TaskStatus $task "completed"
    Write-TasksData $tasksData
    Update-State $tasksData
}

function Fail-Task {
    param([string]$taskId, [string]$message)
    if (-not $taskId) {
        Write-Err "Task id is required"
        return
    }

    if (-not $message) { $message = "Task failed" }

    $tasksData = Read-TasksData
    $task = Get-TaskById $tasksData $taskId
    if (-not $task) {
        Write-Err "Task not found: $taskId"
        return
    }

    Set-TaskError $task $message
    Mark-TaskStatus $task "failed"
    Write-TasksData $tasksData
    Update-State $tasksData
}

function Export-Docx {
    $pandoc = Get-Command pandoc -ErrorAction SilentlyContinue
    if (-not $pandoc) {
        Write-Err "pandoc is required to export DOCX. Install it from https://pandoc.org/installing.html"
        return
    }

    if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }

    $combinedFile = Join-Path $OutputDir $ExportCombinedMarkdown
    $docxFile = Join-Path $OutputDir $ExportDocxFilename

    $sb = New-Object System.Text.StringBuilder

    $overviewReadme = Join-Path $OutputDir "README.md"
    if (Test-Path $overviewReadme) {
        [void]$sb.AppendLine((Get-Content -Raw $overviewReadme))
        [void]$sb.AppendLine("")
    }

    $foldersDir = Join-Path $OutputDir "folders"
    if (Test-Path $foldersDir) {
        $folderReadmes = Get-ChildItem -Path $foldersDir -Recurse -File -Filter "README.md" -ErrorAction SilentlyContinue | Sort-Object FullName
        foreach ($f in $folderReadmes) {
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("---")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine((Get-Content -Raw $f.FullName))
            [void]$sb.AppendLine("")
        }
    }

    $filesDir = Join-Path $OutputDir "files"
    if (Test-Path $filesDir) {
        $mdFiles = Get-ChildItem -Path $filesDir -Recurse -File -Filter "*.md" -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notlike "*_prompt.md" } |
            Sort-Object FullName

        foreach ($f in $mdFiles) {
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("---")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine((Get-Content -Raw $f.FullName))
            [void]$sb.AppendLine("")
        }
    }

    $sb.ToString() | Set-Content -Encoding utf8 $combinedFile

    try {
        if ($ExportToc) {
            & pandoc $combinedFile -o $docxFile --toc | Out-Null
        }
        else {
            & pandoc $combinedFile -o $docxFile | Out-Null
        }

        Write-Success "DOCX exported: $docxFile"
    }
    catch {
        Write-Err "DOCX export failed: $($_.Exception.Message)"
    }
}

#===============================================================================
# Comandos
#===============================================================================

function Show-Status {
    Load-Config
    
    if (Test-Path $StateFile) {
        Write-Host "`n=== SuperDoc State ===" -ForegroundColor Cyan
        Get-Content $StateFile | ConvertFrom-Json | Format-List
    }
    
    if (Test-Path $TasksFile) {
        $tasks = (Get-Content $TasksFile | ConvertFrom-Json).tasks
        Write-Host "`n=== Tasks Summary ===" -ForegroundColor Cyan
        Write-Host "Total: $($tasks.Count)"
        Write-Host "Pending: $(($tasks | Where-Object { $_.status -eq 'pending' }).Count)"
        Write-Host "Scaffolded: $(($tasks | Where-Object { $_.status -eq 'scaffolded' }).Count)"
        Write-Host "In Progress: $(($tasks | Where-Object { $_.status -eq 'in_progress' }).Count)"
        Write-Host "Completed: $(($tasks | Where-Object { $_.status -eq 'completed' }).Count)"
        Write-Host "Failed: $(($tasks | Where-Object { $_.status -eq 'failed' }).Count)"
    }
}

function Set-Language {
    param([string]$lang)
    
    Load-Config
    $supported = $Config.supported_languages
    
    if ($supported -notcontains $lang) {
        Write-Err "Language '$lang' not supported. Available: $($supported -join ', ')"
        return
    }
    
    $Config.language = $lang
    $Config | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 $ConfigFile
    Write-Success "Language set to: $lang"
}

function Reset-System {
    Write-Warn "Resetting system..."
    Remove-Item $TasksFile -ErrorAction SilentlyContinue
    Remove-Item $StateFile -ErrorAction SilentlyContinue
    if (Test-Path $OutputDir) { Remove-Item $OutputDir -Recurse -Force -ErrorAction SilentlyContinue }
    
    @{phase="init"; last_run=$null; total_tasks=0; completed_tasks=0} | ConvertTo-Json -Depth 10 | Set-Content -Encoding utf8 $StateFile
    Write-Success "System reset complete"
}

function Show-Help {
    Write-Host @"

SuperDoc - Automatic Documentation System

Usage: .\superdoc.ps1 [command] [options]

Commands:
  run         Run the full documentation process (default)
  scan        Scan project and (re)generate tasks.json
  scaffold    Generate prompt/analysis/output placeholders for pending tasks
  claim       Claim next task for an agent (outputs JSON to stdout)
  complete    Mark a task as completed: complete <task_id>
  fail        Mark a task as failed: fail <task_id> <message>
  export-docx Export combined Markdown to DOCX using pandoc
  init        Initialize/reset the system
  status      Show current status
  resume      Resume from last state
  config      Show current configuration
  set-lang    Set documentation language (es|en|pt)
  help        Show this help

Examples:
  .\superdoc.ps1 run
  .\superdoc.ps1 scan
  .\superdoc.ps1 scaffold
  .\superdoc.ps1 claim
  .\superdoc.ps1 complete task_1
  .\superdoc.ps1 fail task_1 "Missing information"
  .\superdoc.ps1 export-docx
  .\superdoc.ps1 set-lang en
  .\superdoc.ps1 status

"@
}

#===============================================================================
# Main
#===============================================================================

switch ($Command) {
    "run" {
        Load-Config
        Load-I18n
        if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
        Detect-Technologies
        Scan-TasksIfMissing
        Process-Tasks
    }
    "scan" {
        Load-Config
        Load-I18n
        if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
        Detect-Technologies
        Scan-Folders
        Update-State (Read-TasksData)
    }
    "scaffold" {
        Load-Config
        Load-I18n
        if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
        Scaffold-PendingTasks
    }
    "claim" {
        Load-Config
        Load-I18n
        if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }

        $task = Claim-NextTask $Arg1
        if ($null -eq $task) {
            Write-Output "null"
        }
        else {
            $task | ConvertTo-Json -Depth 30
        }
    }
    "complete" {
        Load-Config
        Complete-Task $Arg1
    }
    "fail" {
        Load-Config
        $message = $ArgRest -join " "
        Fail-Task $Arg1 $message
    }
    "export-docx" {
        Load-Config
        Load-I18n
        if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
        Export-Docx
    }
    "init" { Load-Config; Reset-System }
    "reset" { Load-Config; Reset-System }
    "status" { Show-Status }
    "resume" {
        Load-Config
        Load-I18n
        Process-Tasks
    }
    "config" { Get-Content $ConfigFile }
    "set-lang" { Set-Language $Arg1 }
    "help" { Show-Help }
    "-h" { Show-Help }
    "--help" { Show-Help }
    default {
        Write-Err "Unknown command: $Command"
        Show-Help
    }
}
