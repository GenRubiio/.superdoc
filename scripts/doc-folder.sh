#!/bin/bash
#===============================================================================
# doc-folder.sh - Generación de documentación para carpetas
#===============================================================================

document_folder() {
    local folder_path="$1"
    local output_dir="$2"
    local language="$3"
    
    local folder_name=$(basename "$folder_path")
    local relative_path="${folder_path#$PROJECT_ROOT/}"
    
    # Crear estructura de directorios en output
    local doc_path="$output_dir/folders/${relative_path}"
    mkdir -p "$doc_path"
    
    local output_file="$doc_path/README.md"
    local analysis_file="$doc_path/_analysis.json"
    local prompt_file="$doc_path/_prompt.md"
    
    # Analizar contenido de la carpeta
    analyze_folder "$folder_path" "$analysis_file"
    
    # Generar prompt para el agente AI
    generate_folder_prompt "$folder_path" "$analysis_file" "$language" > "$prompt_file"
    
    # Generar documentación básica (el agente AI completará esto)
    generate_folder_doc "$folder_path" "$analysis_file" "$output_file" "$language"

    LAST_DOC_OUTPUT_FILE="$output_file"
    LAST_DOC_PROMPT_FILE="$prompt_file"
    LAST_DOC_ANALYSIS_FILE="$analysis_file"
    
    echo -e "${GREEN}[OK]${NC} Folder documented: $relative_path" >&2
}

# Analizar contenido de una carpeta
analyze_folder() {
    local folder_path="$1"
    local output_file="$2"
    
    local file_count=$(find "$folder_path" -maxdepth 1 -type f | wc -l)
    local dir_count=$(find "$folder_path" -maxdepth 1 -type d | wc -l)
    dir_count=$((dir_count - 1)) # Excluir la carpeta misma
    
    # Contar por extensión
    local extensions=$(find "$folder_path" -maxdepth 1 -type f -name "*.*" | sed 's/.*\.//' | sort | uniq -c | sort -rn | head -10)
    
    # Listar archivos
    local files=$(find "$folder_path" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null || ls -1 "$folder_path" 2>/dev/null | head -50)
    
    # Listar subdirectorios
    local subdirs=$(find "$folder_path" -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | tail -n +2 || ls -1d "$folder_path"/*/ 2>/dev/null | xargs -n1 basename 2>/dev/null | head -50)
    
    # Detectar tipo de carpeta
    local folder_type="generic"
    
    if [ -f "$folder_path/package.json" ]; then
        folder_type="node_module"
    elif [ -f "$folder_path/composer.json" ]; then
        folder_type="php_package"
    elif echo "$folder_path" | grep -qE "(controllers?|Controllers?)"; then
        folder_type="controllers"
    elif echo "$folder_path" | grep -qE "(models?|Models?)"; then
        folder_type="models"
    elif echo "$folder_path" | grep -qE "(views?|Views?|components?|Components?)"; then
        folder_type="views"
    elif echo "$folder_path" | grep -qE "(routes?|Routes?)"; then
        folder_type="routes"
    elif echo "$folder_path" | grep -qE "(config|Config)"; then
        folder_type="config"
    elif echo "$folder_path" | grep -qE "(utils?|Utils?|helpers?|Helpers?)"; then
        folder_type="utilities"
    elif echo "$folder_path" | grep -qE "(services?|Services?)"; then
        folder_type="services"
    elif echo "$folder_path" | grep -qE "(middleware|Middleware)"; then
        folder_type="middleware"
    elif echo "$folder_path" | grep -qE "(assets?|Assets?|public|Public|static|Static)"; then
        folder_type="assets"
    elif echo "$folder_path" | grep -qE "(tests?|Tests?|spec|Spec)"; then
        folder_type="tests"
    fi
    
    # Crear JSON de análisis
    jq -n \
        --arg path "$folder_path" \
        --arg name "$(basename "$folder_path")" \
        --arg type "$folder_type" \
        --argjson file_count "$file_count" \
        --argjson dir_count "$dir_count" \
        --arg files "$files" \
        --arg subdirs "$subdirs" \
        '{
            path: $path,
            name: $name,
            type: $type,
            file_count: $file_count,
            dir_count: $dir_count,
            files: ($files | split("\n") | map(select(. != ""))),
            subdirectories: ($subdirs | split("\n") | map(select(. != ""))),
            analyzed_at: (now | todate)
        }' > "$output_file"
}

# Generar prompt para agente AI
generate_folder_prompt() {
    local folder_path="$1"
    local analysis_file="$2"
    local language="$3"
    
    local i18n_file="$SCRIPT_DIR/i18n/$language.json"
    local prompt_text=$(jq -r '.prompts.analyze_folder' "$i18n_file")
    
    cat << EOF
# Documentation Task

$prompt_text

## Folder Information
- **Path**: $folder_path
- **Name**: $(basename "$folder_path")

## Analysis Data
\`\`\`json
$(cat "$analysis_file")
\`\`\`

## Instructions
1. $(jq -r '.prompts.describe_purpose' "$i18n_file") folder
2. $(jq -r '.prompts.list_exports' "$i18n_file")
3. $(jq -r '.prompts.explain_logic' "$i18n_file")

## Output Language
Generate documentation in: **$language**
EOF
}

# Generar documentación básica de carpeta
generate_folder_doc() {
    local folder_path="$1"
    local analysis_file="$2"
    local output_file="$3"
    local language="$4"
    
    local folder_name=$(jq -r '.name' "$analysis_file")
    local folder_type=$(jq -r '.type' "$analysis_file")
    local file_count=$(jq -r '.file_count' "$analysis_file")
    local dir_count=$(jq -r '.dir_count' "$analysis_file")
    
    local i18n_file="$SCRIPT_DIR/i18n/$language.json"
    local title=$(jq -r '.templates.folder_title' "$i18n_file")
    local toc=$(jq -r '.templates.table_of_contents' "$i18n_file")
    local last_updated=$(jq -r '.templates.last_updated' "$i18n_file")
    local description=$(jq -r '.docs.description' "$i18n_file")
    local structure=$(jq -r '.docs.structure' "$i18n_file")
    
    cat << EOF > "$output_file"
# $title: $folder_name

> $last_updated: $(date '+%Y-%m-%d %H:%M:%S')

## $toc

1. [$description](#descripción)
2. [$structure](#estructura)
3. [Archivos](#archivos)
4. [Subdirectorios](#subdirectorios)

---

## $description

**Tipo**: \`$folder_type\`

<!-- TODO: AI should complete this section -->
_Pendiente de documentación detallada por el agente AI._

---

## $structure

- **Archivos**: $file_count
- **Subdirectorios**: $dir_count

---

## Archivos

$(jq -r '.files[]' "$analysis_file" 2>/dev/null | while read file; do
    echo "- \`$file\`"
done)

---

## Subdirectorios

$(jq -r '.subdirectories[]' "$analysis_file" 2>/dev/null | while read dir; do
    echo "- 📁 \`$dir/\`"
done)

---

_Documentación generada automáticamente por SuperDoc_
EOF
}
