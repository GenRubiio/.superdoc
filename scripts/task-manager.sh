#!/bin/bash
#===============================================================================
# task-manager.sh - Gestión de tareas de documentación
#===============================================================================

# Obtener siguiente tarea pendiente (ordenada por prioridad)
get_next_task() {
    local tasks_file="$1"
    
    if [ ! -f "$tasks_file" ]; then
        echo "null"
        return
    fi
    
    # Obtener primera tarea pendiente ordenada por prioridad
    jq '[.tasks[] | select(.status == "pending")] | sort_by(.priority) | .[0] // null' "$tasks_file"
}

# Obtener siguiente tarea por estado (ordenada por prioridad)
get_next_task_by_status() {
    local tasks_file="$1"
    local status="$2"
    
    if [ ! -f "$tasks_file" ]; then
        echo "null"
        return
    fi
    
    jq --arg status "$status" '[.tasks[] | select(.status == $status)] | sort_by(.priority) | .[0] // null' "$tasks_file"
}

# Actualizar campos arbitrarios de una tarea (merge de objeto JSON)
update_task_fields() {
    local tasks_file="$1"
    local task_id="$2"
    local fields_json="$3"
    
    jq --arg id "$task_id" --argjson fields "$fields_json" \
        '(.tasks[] | select(.id == $id)) |= (. + $fields)' \
        "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
}

# Marcar estado de tarea
mark_task_status() {
    local tasks_file="$1"
    local task_id="$2"
    local status="$3"
    
    local timestamp=$(date -Iseconds)
    
    case "$status" in
        "scaffolded")
            jq --arg id "$task_id" --arg status "$status" --arg time "$timestamp" \
                '(.tasks[] | select(.id == $id)) |= . + {status: $status, scaffolded_at: $time, updated_at: $time}' \
                "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
            ;;
        "in_progress")
            jq --arg id "$task_id" --arg status "$status" --arg time "$timestamp" \
                '(.tasks[] | select(.id == $id)) |= . + {status: $status, started_at: $time, updated_at: $time}' \
                "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
            ;;
        "completed")
            jq --arg id "$task_id" --arg status "$status" --arg time "$timestamp" \
                '(.tasks[] | select(.id == $id)) |= . + {status: $status, completed_at: $time, updated_at: $time}' \
                "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
            ;;
        "failed")
            jq --arg id "$task_id" --arg status "$status" --arg time "$timestamp" \
                '(.tasks[] | select(.id == $id)) |= . + {status: $status, failed_at: $time, updated_at: $time}' \
                "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
            ;;
        *)
            jq --arg id "$task_id" --arg status "$status" --arg time "$timestamp" \
                '(.tasks[] | select(.id == $id)) |= . + {status: $status, updated_at: $time}' \
                "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
            ;;
    esac
}

# Guardar error en una tarea
set_task_error() {
    local tasks_file="$1"
    local task_id="$2"
    local error_message="$3"
    
    local timestamp=$(date -Iseconds)
    
    jq --arg id "$task_id" --arg msg "$error_message" --arg time "$timestamp" \
        '(.tasks[] | select(.id == $id)) |= . + {last_error: $msg, updated_at: $time}' \
        "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
}

# Obtener estadísticas de tareas
get_task_stats() {
    local tasks_file="$1"
    
    jq '{
        total: (.tasks | length),
        pending: ([.tasks[] | select(.status == "pending")] | length),
        scaffolded: ([.tasks[] | select(.status == "scaffolded")] | length),
        in_progress: ([.tasks[] | select(.status == "in_progress")] | length),
        completed: ([.tasks[] | select(.status == "completed")] | length),
        failed: ([.tasks[] | select(.status == "failed")] | length)
    }' "$tasks_file"
}

# Listar tareas por estado
list_tasks_by_status() {
    local tasks_file="$1"
    local status="$2"
    
    jq --arg status "$status" '[.tasks[] | select(.status == $status)]' "$tasks_file"
}

# Reintentar tareas fallidas
retry_failed_tasks() {
    local tasks_file="$1"
    
    jq '(.tasks[] | select(.status == "failed")).status = "pending"' \
        "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
    
    local count=$(jq '[.tasks[] | select(.status == "pending")] | length' "$tasks_file")
    echo "Reset $count failed tasks to pending"
}

# Agregar tarea manualmente
add_manual_task() {
    local tasks_file="$1"
    local type="$2"
    local path="$3"
    local priority="${4:-5}"
    local description="${5:-Manual task}"
    
    local max_id=$(jq '[.tasks[].id | ltrimstr("task_") | tonumber] | max // 0' "$tasks_file")
    local new_id=$((max_id + 1))
    
    local task=$(jq -n \
        --arg id "task_$new_id" \
        --arg type "$type" \
        --arg path "$path" \
        --argjson priority "$priority" \
        --arg description "$description" \
        '{
            id: $id,
            type: $type,
            path: $path,
            priority: $priority,
            description: $description,
            status: "pending",
            created_at: (now | todate),
            started_at: null,
            completed_at: null
        }')
    
    jq --argjson task "$task" '.tasks += [$task]' "$tasks_file" > "$tasks_file.tmp" \
        && mv "$tasks_file.tmp" "$tasks_file"
    
    echo "Added task: task_$new_id"
}

# Eliminar tarea
remove_task() {
    local tasks_file="$1"
    local task_id="$2"
    
    jq --arg id "$task_id" 'del(.tasks[] | select(.id == $id))' \
        "$tasks_file" > "$tasks_file.tmp" && mv "$tasks_file.tmp" "$tasks_file"
    
    echo "Removed task: $task_id"
}

# Exportar tareas a formato legible
export_tasks_report() {
    local tasks_file="$1"
    local output_file="$2"
    
    {
        echo "# SuperDoc Tasks Report"
        echo "Generated: $(date)"
        echo ""
        echo "## Summary"
        get_task_stats "$tasks_file" | jq -r 'to_entries[] | "- \(.key): \(.value)"'
        echo ""
        echo "## Pending Tasks"
        jq -r '.tasks[] | select(.status == "pending") | "- [\(.priority)] \(.path) - \(.description)"' "$tasks_file"
        echo ""
        echo "## Completed Tasks"
        jq -r '.tasks[] | select(.status == "completed") | "- \(.path) (completed: \(.completed_at))"' "$tasks_file"
        echo ""
        echo "## Failed Tasks"
        jq -r '.tasks[] | select(.status == "failed") | "- \(.path) - \(.description)"' "$tasks_file"
    } > "$output_file"
    
    echo "Report exported to: $output_file"
}
