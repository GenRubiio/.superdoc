#!/bin/bash
#===============================================================================
# scan-folders.sh - Escaneo de carpetas y generación de tareas
#===============================================================================

run_folder_scan() {
    local project_root="$1"
    local tasks_file="$2"
    local config_file="$3"
    
    # Cargar exclusiones del config
    local -a EXCLUDE_DIRS
    local -a EXCLUDE_FILES
    mapfile -t EXCLUDE_DIRS < <(jq -r '.exclude_dirs[]' "$config_file")
    mapfile -t EXCLUDE_FILES < <(jq -r '.exclude_files[]' "$config_file")

    is_excluded_dir() {
        local name="$1"
        for ex in "${EXCLUDE_DIRS[@]}"; do
            if [ "$name" == "$ex" ]; then
                return 0
            fi
        done
        return 1
    }

    is_excluded_file() {
        local filename="$1"
        for pattern in "${EXCLUDE_FILES[@]}"; do
            if [[ "$filename" == $pattern ]]; then
                return 0
            fi
        done
        return 1
    }
    
    # Inicializar archivo de tareas
    echo '{"created_at": "'$(date -Iseconds)'", "tasks": []}' > "$tasks_file"
    
    local task_id=0
    
    # Función para agregar tarea
    add_task() {
        local type="$1"
        local path="$2"
        local priority="$3"
        local description="$4"

        local relative_path="${path#$project_root/}"
        if [ "$relative_path" == "$path" ]; then
            relative_path="."
        fi
        relative_path="${relative_path%/}"
        
        task_id=$((task_id + 1))
        
        local task=$(jq -n \
            --arg id "task_$task_id" \
            --arg type "$type" \
            --arg path "$path" \
            --arg relative_path "$relative_path" \
            --arg priority "$priority" \
            --arg description "$description" \
            --arg status "pending" \
            --arg created_at "$(date -Iseconds)" \
            '{
                id: $id,
                type: $type,
                path: $path,
                relative_path: $relative_path,
                priority: ($priority | tonumber),
                description: $description,
                status: $status,
                attempts: 0,
                last_error: null,
                output_file: null,
                prompt_file: null,
                analysis_file: null,
                claimed_by: null,
                claimed_at: null,
                created_at: $created_at,
                scaffolded_at: null,
                started_at: null,
                completed_at: null
                ,failed_at: null,
                updated_at: $created_at
            }')
        
        # Agregar tarea al archivo
        jq --argjson task "$task" '.tasks += [$task]' "$tasks_file" > "$tasks_file.tmp" \
            && mv "$tasks_file.tmp" "$tasks_file"
    }
    
    # Tarea inicial: Overview del proyecto
    add_task "overview" "$project_root" "1" "Generate project overview documentation"
    
    # Escanear carpetas principales (primer nivel)
    echo -e "${BLUE}[INFO]${NC} Scanning main directories..."
    
    for dir in "$project_root"/*/; do
        if [ -d "$dir" ]; then
            local dirname=$(basename "${dir%/}")
            
            # Verificar si está excluida
            if is_excluded_dir "$dirname"; then
                echo -e "${YELLOW}[SKIP]${NC} Excluded directory: $dirname"
                continue
            fi
            
            # Agregar tarea para documentar carpeta principal
            local dir_path="${dir%/}"
            add_task "folder" "$dir_path" "2" "Document main folder: $dirname"
            
            # Escanear subcarpetas
            scan_subdirectories "$dir_path" 0 5 3
        fi
    done
    
    # Escanear archivos de configuración en raíz
    echo -e "${BLUE}[INFO]${NC} Scanning root config files..."
    
    for file in "$project_root"/*; do
        if [ -f "$file" ]; then
            local filename=$(basename "$file")
            local ext="${filename##*.}"
            
            # Verificar si está excluido
            if is_excluded_file "$filename"; then
                continue
            fi
            
            # Solo documentar archivos importantes
            case "$filename" in
                "README.md"|"docker-compose.yml"|"docker-compose.yaml"|"Dockerfile"|"package.json"|"composer.json"|".gitignore")
                    add_task "file" "$file" "2" "Document root file: $filename"
                    ;;
            esac
        fi
    done
    
    local total_tasks=$(jq '.tasks | length' "$tasks_file")
    echo -e "${GREEN}[OK]${NC} Scan complete. Total tasks generated: $total_tasks"
}

# Función recursiva para escanear subdirectorios
scan_subdirectories() {
    local parent_dir="$1"
    local current_depth="$2"
    local max_depth="$3"
    local base_priority="$4"

    if [ "$current_depth" -ge "$max_depth" ]; then
        return
    fi

    local parent_glob="$parent_dir"
    if [[ "$parent_glob" != */ ]]; then
        parent_glob="$parent_glob/"
    fi

    for dir in "$parent_glob"*/; do
        if [ -d "$dir" ]; then
            local dir_path="${dir%/}"
            local dirname=$(basename "$dir_path")

            if is_excluded_dir "$dirname"; then
                continue
            fi

            local priority=$((base_priority + current_depth))
            if [ $priority -gt 10 ]; then
                priority=10
            fi

            add_task "folder" "$dir_path" "$priority" "Document subfolder: $dirname"

            scan_important_files "$dir_path" "$priority"

            scan_subdirectories "$dir_path" $((current_depth + 1)) "$max_depth" "$base_priority"
        fi
    done
}

# Escanear archivos importantes en una carpeta
scan_important_files() {
    local folder="$1"
    local priority="$2"
    
    # Archivos de configuración importantes
    local important_files=("package.json" "composer.json" "README.md" "index.js" "index.ts" "main.js" "main.ts" "app.js" "app.ts" "routes.js" "routes.php" "web.php" "api.php")
    
    for filename in "${important_files[@]}"; do
        if [ -f "$folder/$filename" ]; then
            add_task "file" "$folder/$filename" "$priority" "Document important file: $filename"
        fi
    done
}
