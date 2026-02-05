#!/bin/bash
#===============================================================================
# SuperDoc - Sistema de Documentación Automática
# Versión: 1.0.0
# 
# Este script es el punto de entrada principal del sistema de documentación.
# Puede ejecutarse infinitamente hasta completar todas las tareas.
#===============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/config.json"
TASKS_FILE="$SCRIPT_DIR/tasks.json"
STATE_FILE="$SCRIPT_DIR/state.json"
LOCK_FILE="$SCRIPT_DIR/.superdoc.lock"

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

#===============================================================================
# Funciones de utilidad
#===============================================================================

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1" >&2
}

log_success() {
    echo -e "${GREEN}[OK]${NC} $1" >&2
}

log_warning() {
    echo -e "${YELLOW}[WARN]${NC} $1" >&2
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
}

log_task() {
    echo -e "${CYAN}[TASK]${NC} $1" >&2
}

# Cargar configuración
load_config() {
    if [ ! -f "$CONFIG_FILE" ]; then
        log_error "Config file not found: $CONFIG_FILE"
        exit 1
    fi
    
    LANGUAGE=$(jq -r '.language' "$CONFIG_FILE")
    PROJECT_ROOT=$(jq -r '.project_root' "$CONFIG_FILE")
    OUTPUT_DIR=$(jq -r '.output_dir' "$CONFIG_FILE")
    TASK_MODE=$(jq -r '.task_mode // "auto"' "$CONFIG_FILE")
    AUTO_COMPLETE_SCAFFOLD=$(jq -r '.auto_complete_scaffold // true' "$CONFIG_FILE")
    EXPORT_DOCX_FILENAME=$(jq -r '.export.docx_filename // "documentation.docx"' "$CONFIG_FILE")
    EXPORT_COMBINED_MARKDOWN=$(jq -r '.export.combined_markdown // "_combined.md"' "$CONFIG_FILE")
    EXPORT_TOC=$(jq -r '.export.toc // true' "$CONFIG_FILE")
    
    # Resolver rutas relativas
    if [[ "$PROJECT_ROOT" == ".."* ]]; then
        PROJECT_ROOT="$SCRIPT_DIR/$PROJECT_ROOT"
    fi
    if [[ "$OUTPUT_DIR" == "./"* ]]; then
        OUTPUT_DIR="$SCRIPT_DIR/${OUTPUT_DIR:2}"
    fi
    
    log_info "Language: $LANGUAGE"
    log_info "Project root: $PROJECT_ROOT"
    log_info "Output dir: $OUTPUT_DIR"
    log_info "Task mode: $TASK_MODE"
}

# Cargar traducciones
load_i18n() {
    I18N_FILE="$SCRIPT_DIR/i18n/$LANGUAGE.json"
    if [ ! -f "$I18N_FILE" ]; then
        log_warning "i18n file not found for '$LANGUAGE', falling back to 'en'"
        I18N_FILE="$SCRIPT_DIR/i18n/en.json"
    fi
}

# Obtener traducción
t() {
    local key="$1"
    jq -r ".$key // \"$key\"" "$I18N_FILE"
}

# Verificar dependencias
check_dependencies() {
    local deps=("jq" "find" "grep")
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            log_error "Dependency not found: $dep"
            exit 1
        fi
    done
    log_success "All dependencies found"
}

# Crear lock file
acquire_lock() {
    if [ -f "$LOCK_FILE" ]; then
        local pid=$(cat "$LOCK_FILE")
        if kill -0 "$pid" 2>/dev/null; then
            log_error "Another instance is running (PID: $pid)"
            exit 1
        fi
    fi
    echo $$ > "$LOCK_FILE"
}

# Liberar lock file
release_lock() {
    rm -f "$LOCK_FILE"
}

# Cleanup al salir
cleanup() {
    release_lock
    log_info "SuperDoc stopped"
}

trap cleanup EXIT

#===============================================================================
# Funciones principales
#===============================================================================

# Inicializar sistema
initialize() {
    check_dependencies
    load_config
    load_i18n

    log_info "$(t 'system.starting')"
    
    # Crear directorio de output si no existe
    mkdir -p "$OUTPUT_DIR"
    
    # Inicializar estado si no existe
    if [ ! -f "$STATE_FILE" ]; then
        echo '{"phase": "init", "last_run": null, "total_tasks": 0, "completed_tasks": 0}' > "$STATE_FILE"
    fi
}

# Fase 1: Detectar tecnologías
detect_technologies() {
    log_info "$(t 'tech.detecting')"
    source "$SCRIPT_DIR/scripts/detect-tech.sh"
    run_tech_detection "$PROJECT_ROOT" "$OUTPUT_DIR/technologies.json"
}

# Fase 2: Escanear carpetas y generar tareas
scan_and_generate_tasks() {
    log_info "$(t 'scan.scanning')"
    source "$SCRIPT_DIR/scripts/scan-folders.sh"
    run_folder_scan "$PROJECT_ROOT" "$TASKS_FILE" "$CONFIG_FILE"
}

scan_tasks_if_missing() {
    if [ -f "$TASKS_FILE" ]; then
        log_info "Tasks file exists, skipping scan: $TASKS_FILE"
        return
    fi
    scan_and_generate_tasks
}

require_tasks_file() {
    if [ ! -f "$TASKS_FILE" ]; then
        log_error "Tasks file not found. Run scan first."
        exit 1
    fi
}

get_task_by_id() {
    local task_id="$1"
    jq --arg id "$task_id" '.tasks[] | select(.id == $id) // null' "$TASKS_FILE"
}

increment_task_attempts() {
    local task_id="$1"
    jq --arg id "$task_id" '(.tasks[] | select(.id == $id)).attempts |= ((. // 0) + 1)' \
        "$TASKS_FILE" > "$TASKS_FILE.tmp" && mv "$TASKS_FILE.tmp" "$TASKS_FILE"
}

scaffold_task() {
    local task_json="$1"

    source "$SCRIPT_DIR/scripts/doc-folder.sh"
    source "$SCRIPT_DIR/scripts/doc-file.sh"
    source "$SCRIPT_DIR/scripts/doc-overview.sh"
    source "$SCRIPT_DIR/scripts/task-manager.sh"

    local task_id=$(echo "$task_json" | jq -r '.id')
    local task_type=$(echo "$task_json" | jq -r '.type')
    local task_path=$(echo "$task_json" | jq -r '.path')

    LAST_DOC_OUTPUT_FILE=""
    LAST_DOC_PROMPT_FILE=""
    LAST_DOC_ANALYSIS_FILE=""

    local exit_code=0
    set +e
    case "$task_type" in
        "folder")
            document_folder "$task_path" "$OUTPUT_DIR" "$LANGUAGE"
            exit_code=$?
            ;;
        "file")
            document_file "$task_path" "$OUTPUT_DIR" "$LANGUAGE"
            exit_code=$?
            ;;
        "overview")
            generate_overview "$PROJECT_ROOT" "$OUTPUT_DIR" "$LANGUAGE"
            exit_code=$?
            ;;
        *)
            exit_code=2
            ;;
    esac
    set -e

    if [ $exit_code -ne 0 ]; then
        set_task_error "$TASKS_FILE" "$task_id" "Scaffold failed (exit code: $exit_code)"
        mark_task_status "$TASKS_FILE" "$task_id" "failed"
        return 1
    fi

    local fields=$(jq -n \
        --arg output "$LAST_DOC_OUTPUT_FILE" \
        --arg prompt "$LAST_DOC_PROMPT_FILE" \
        --arg analysis "$LAST_DOC_ANALYSIS_FILE" \
        '{output_file: $output, prompt_file: $prompt, analysis_file: $analysis}')

    update_task_fields "$TASKS_FILE" "$task_id" "$fields"
    mark_task_status "$TASKS_FILE" "$task_id" "scaffolded"
    return 0
}

scaffold_pending_tasks() {
    source "$SCRIPT_DIR/scripts/task-manager.sh"

    while true; do
        local next_task=$(get_next_task_by_status "$TASKS_FILE" "pending")

        if [ -z "$next_task" ] || [ "$next_task" == "null" ]; then
            break
        fi

        local task_id=$(echo "$next_task" | jq -r '.id')
        local task_path=$(echo "$next_task" | jq -r '.path')

        log_task "Scaffolding: $task_path"

        if scaffold_task "$next_task"; then
            if [ "$AUTO_COMPLETE_SCAFFOLD" == "true" ]; then
                mark_task_status "$TASKS_FILE" "$task_id" "completed"
            fi
        fi

        update_state
        sleep 0.1
    done
}

claim_next_task() {
    local agent_id="$1"
    if [ -z "$agent_id" ]; then
        agent_id=$(hostname 2>/dev/null || echo "agent")
    fi

    require_tasks_file
    source "$SCRIPT_DIR/scripts/task-manager.sh"

    local task=$(get_next_task_by_status "$TASKS_FILE" "scaffolded")
    local needs_scaffold=false

    if [ -z "$task" ] || [ "$task" == "null" ]; then
        task=$(get_next_task_by_status "$TASKS_FILE" "pending")
        needs_scaffold=true
    fi

    if [ -z "$task" ] || [ "$task" == "null" ]; then
        echo "null"
        return 0
    fi

    local task_id=$(echo "$task" | jq -r '.id')

    if [ "$needs_scaffold" == "true" ]; then
        if ! scaffold_task "$task"; then
            echo "null"
            return 1
        fi
    fi

    increment_task_attempts "$task_id"
    mark_task_status "$TASKS_FILE" "$task_id" "in_progress"

    local now=$(date -Iseconds)
    local fields=$(jq -n --arg agent "$agent_id" --arg time "$now" '{claimed_by: $agent, claimed_at: $time}')
    update_task_fields "$TASKS_FILE" "$task_id" "$fields"

    get_task_by_id "$task_id"
}

complete_task() {
    local task_id="$1"
    if [ -z "$task_id" ]; then
        log_error "Task id is required"
        exit 1
    fi
    require_tasks_file
    source "$SCRIPT_DIR/scripts/task-manager.sh"
    mark_task_status "$TASKS_FILE" "$task_id" "completed"
    update_state
}

fail_task() {
    local task_id="$1"
    local message="$2"
    if [ -z "$task_id" ]; then
        log_error "Task id is required"
        exit 1
    fi
    require_tasks_file
    source "$SCRIPT_DIR/scripts/task-manager.sh"
    set_task_error "$TASKS_FILE" "$task_id" "$message"
    mark_task_status "$TASKS_FILE" "$task_id" "failed"
    update_state
}

export_docx() {
    if ! command -v pandoc &> /dev/null; then
        log_error "pandoc is required to export DOCX. Install it from https://pandoc.org/installing.html"
        return 1
    fi

    mkdir -p "$OUTPUT_DIR"

    local combined_file="$OUTPUT_DIR/$EXPORT_COMBINED_MARKDOWN"
    local docx_file="$OUTPUT_DIR/$EXPORT_DOCX_FILENAME"

    {
        if [ -f "$OUTPUT_DIR/README.md" ]; then
            cat "$OUTPUT_DIR/README.md"
            echo ""
        fi

        if [ -d "$OUTPUT_DIR/folders" ]; then
            while IFS= read -r f; do
                echo ""
                echo "---"
                echo ""
                cat "$f"
                echo ""
            done < <(find "$OUTPUT_DIR/folders" -type f -name "README.md" | sort)
        fi

        if [ -d "$OUTPUT_DIR/files" ]; then
            while IFS= read -r f; do
                echo ""
                echo "---"
                echo ""
                cat "$f"
                echo ""
            done < <(find "$OUTPUT_DIR/files" -type f -name "*.md" ! -name "*_prompt.md" | sort)
        fi
    } > "$combined_file"

    if [ "$EXPORT_TOC" == "true" ]; then
        pandoc "$combined_file" -o "$docx_file" --toc
    else
        pandoc "$combined_file" -o "$docx_file"
    fi

    log_success "DOCX exported: $docx_file"
}

# Fase 3: Procesar tareas
process_tasks() {
    log_info "$(t 'docs.generating')"
    source "$SCRIPT_DIR/scripts/task-manager.sh"

    require_tasks_file

    if [ "$TASK_MODE" == "agent" ]; then
        scaffold_pending_tasks
        log_success "Scaffold complete. Use 'claim' to get tasks for your agent."
        return
    fi
    
    while true; do
        local next_task=$(get_next_task_by_status "$TASKS_FILE" "pending")
        
        if [ -z "$next_task" ] || [ "$next_task" == "null" ]; then
            log_success "$(t 'system.finished')"
            break
        fi
        
        local task_id=$(echo "$next_task" | jq -r '.id')
        local task_type=$(echo "$next_task" | jq -r '.type')
        local task_path=$(echo "$next_task" | jq -r '.path')
        
        log_task "Processing: $task_path"

        increment_task_attempts "$task_id"
        
        # Marcar como en progreso
        mark_task_status "$TASKS_FILE" "$task_id" "in_progress"

        LAST_DOC_OUTPUT_FILE=""
        LAST_DOC_PROMPT_FILE=""
        LAST_DOC_ANALYSIS_FILE=""

        local exit_code=0
        set +e
        
        # Ejecutar tarea según tipo
        case "$task_type" in
            "folder")
                source "$SCRIPT_DIR/scripts/doc-folder.sh"
                document_folder "$task_path" "$OUTPUT_DIR" "$LANGUAGE"
                exit_code=$?
                ;;
            "file")
                source "$SCRIPT_DIR/scripts/doc-file.sh"
                document_file "$task_path" "$OUTPUT_DIR" "$LANGUAGE"
                exit_code=$?
                ;;
            "overview")
                source "$SCRIPT_DIR/scripts/doc-overview.sh"
                generate_overview "$PROJECT_ROOT" "$OUTPUT_DIR" "$LANGUAGE"
                exit_code=$?
                ;;
            *)
                log_warning "Unknown task type: $task_type"
                exit_code=2
                ;;
        esac

        set -e

        if [ $exit_code -eq 0 ]; then
            local fields=$(jq -n \
                --arg output "$LAST_DOC_OUTPUT_FILE" \
                --arg prompt "$LAST_DOC_PROMPT_FILE" \
                --arg analysis "$LAST_DOC_ANALYSIS_FILE" \
                '{output_file: $output, prompt_file: $prompt, analysis_file: $analysis}')

            update_task_fields "$TASKS_FILE" "$task_id" "$fields"
            mark_task_status "$TASKS_FILE" "$task_id" "completed"
        else
            set_task_error "$TASKS_FILE" "$task_id" "Task failed (exit code: $exit_code)"
            mark_task_status "$TASKS_FILE" "$task_id" "failed"
        fi
        
        # Actualizar estado
        update_state
        
        # Pequeña pausa para no saturar
        sleep 0.5
    done
}

# Actualizar estado
update_state() {
    local total=$(jq '.tasks | length' "$TASKS_FILE")
    local completed=$(jq '[.tasks[] | select(.status == "completed")] | length' "$TASKS_FILE")
    local now=$(date -Iseconds)
    
    jq --arg now "$now" --argjson total "$total" --argjson completed "$completed" \
        '.last_run = $now | .total_tasks = $total | .completed_tasks = $completed' \
        "$STATE_FILE" > "$STATE_FILE.tmp" && mv "$STATE_FILE.tmp" "$STATE_FILE"
    
    log_info "Progress: $completed / $total tasks completed"
}

# Mostrar ayuda
show_help() {
    echo "SuperDoc - Automatic Documentation System"
    echo ""
    echo "Usage: $0 [command] [options]"
    echo ""
    echo "Commands:"
    echo "  run         Run the full documentation process (default)"
    echo "  scan        Scan project and (re)generate tasks.json"
    echo "  scaffold    Generate prompt/analysis/output placeholders for pending tasks"
    echo "  claim       Claim next task for an agent (outputs JSON to stdout)"
    echo "  complete    Mark a task as completed: complete <task_id>"
    echo "  fail        Mark a task as failed: fail <task_id> <message>"
    echo "  export-docx Export combined Markdown to DOCX using pandoc"
    echo "  init        Initialize/reset the system"
    echo "  status      Show current status"
    echo "  resume      Resume from last state"
    echo "  config      Show current configuration"
    echo "  set-lang    Set documentation language (es|en|pt)"
    echo ""
    echo "Options:"
    echo "  -h, --help  Show this help"
    echo "  -v          Verbose output"
    echo ""
}

# Mostrar estado
show_status() {
    if [ ! -f "$STATE_FILE" ]; then
        log_info "System not initialized"
        return
    fi
    
    echo ""
    echo "=== SuperDoc Status ==="
    jq '.' "$STATE_FILE"
    
    if [ -f "$TASKS_FILE" ]; then
        echo ""
        echo "=== Tasks Summary ==="
        local total=$(jq '.tasks | length' "$TASKS_FILE")
        local pending=$(jq '[.tasks[] | select(.status == "pending")] | length' "$TASKS_FILE")
        local scaffolded=$(jq '[.tasks[] | select(.status == "scaffolded")] | length' "$TASKS_FILE")
        local in_progress=$(jq '[.tasks[] | select(.status == "in_progress")] | length' "$TASKS_FILE")
        local completed=$(jq '[.tasks[] | select(.status == "completed")] | length' "$TASKS_FILE")
        local failed=$(jq '[.tasks[] | select(.status == "failed")] | length' "$TASKS_FILE")
        
        echo "Total: $total"
        echo "Pending: $pending"
        echo "Scaffolded: $scaffolded"
        echo "In Progress: $in_progress"
        echo "Completed: $completed"
        echo "Failed: $failed"
    fi
    echo ""
}

# Cambiar idioma
set_language() {
    local new_lang="$1"
    local supported=$(jq -r '.supported_languages[]' "$CONFIG_FILE" | tr '\n' ' ')
    
    if [[ ! " $supported " =~ " $new_lang " ]]; then
        log_error "Language '$new_lang' not supported. Available: $supported"
        exit 1
    fi
    
    jq --arg lang "$new_lang" '.language = $lang' "$CONFIG_FILE" > "$CONFIG_FILE.tmp" \
        && mv "$CONFIG_FILE.tmp" "$CONFIG_FILE"
    
    log_success "Language set to: $new_lang"
}

# Reset/Init sistema
reset_system() {
    log_warning "Resetting system..."
    rm -f "$TASKS_FILE" "$STATE_FILE"
    rm -rf "$OUTPUT_DIR"/*
    echo '{"phase": "init", "last_run": null, "total_tasks": 0, "completed_tasks": 0}' > "$STATE_FILE"
    log_success "System reset complete"
}

#===============================================================================
# Main
#===============================================================================

main() {
    local command="${1:-run}"
    
    case "$command" in
        "run")
            acquire_lock
            initialize
            detect_technologies
            scan_tasks_if_missing
            process_tasks
            ;;
        "scan")
            acquire_lock
            initialize
            detect_technologies
            scan_and_generate_tasks
            update_state
            ;;
        "scaffold")
            acquire_lock
            initialize
            scaffold_pending_tasks
            ;;
        "claim")
            acquire_lock
            initialize
            claim_next_task "$2"
            ;;
        "complete")
            acquire_lock
            initialize
            complete_task "$2"
            ;;
        "fail")
            acquire_lock
            initialize
            fail_task "$2" "$3"
            ;;
        "export-docx")
            acquire_lock
            initialize
            export_docx
            ;;
        "init"|"reset")
            load_config
            reset_system
            ;;
        "status")
            load_config
            show_status
            ;;
        "resume")
            acquire_lock
            initialize
            process_tasks
            ;;
        "config")
            cat "$CONFIG_FILE" | jq '.'
            ;;
        "set-lang")
            load_config
            set_language "$2"
            ;;
        "-h"|"--help"|"help")
            show_help
            ;;
        *)
            log_error "Unknown command: $command"
            show_help
            exit 1
            ;;
    esac
}

main "$@"
