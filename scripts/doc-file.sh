#!/bin/bash
#===============================================================================
# doc-file.sh - Generación de documentación para archivos
#===============================================================================

document_file() {
    local file_path="$1"
    local output_dir="$2"
    local language="$3"
    
    local file_name=$(basename "$file_path")
    local base_name="$file_name"
    local file_ext=""
    if [[ "$file_name" == .* ]]; then
        if [[ "$file_name" == .*.* ]]; then
            file_ext="${file_name##*.}"
            base_name="${file_name%.*}"
        else
            file_ext=""
            base_name="$file_name"
        fi
    else
        if [[ "$file_name" == *.* ]]; then
            file_ext="${file_name##*.}"
            base_name="${file_name%.*}"
        else
            file_ext=""
            base_name="$file_name"
        fi
    fi
    local relative_path="${file_path#$PROJECT_ROOT/}"
    local dir_path=$(dirname "$relative_path")
    
    # Crear estructura de directorios en output
    local doc_path="$output_dir/files/$dir_path"
    mkdir -p "$doc_path"
    
    local output_file="$doc_path/${base_name}.md"
    local analysis_file="$doc_path/${base_name}_analysis.json"
    
    # Analizar archivo
    analyze_file "$file_path" "$analysis_file"
    
    # Generar prompt para el agente AI
    generate_file_prompt "$file_path" "$analysis_file" "$language" > "$doc_path/${base_name}_prompt.md"
    
    # Generar documentación básica
    generate_file_doc "$file_path" "$analysis_file" "$output_file" "$language"

    LAST_DOC_OUTPUT_FILE="$output_file"
    LAST_DOC_PROMPT_FILE="$doc_path/${base_name}_prompt.md"
    LAST_DOC_ANALYSIS_FILE="$analysis_file"
    
    echo -e "${GREEN}[OK]${NC} File documented: $relative_path" >&2
}

# Analizar un archivo
analyze_file() {
    local file_path="$1"
    local output_file="$2"
    
    local file_name=$(basename "$file_path")
    local file_ext=""
    if [[ "$file_name" == .* ]]; then
        if [[ "$file_name" == .*.* ]]; then
            file_ext="${file_name##*.}"
        else
            file_ext=""
        fi
    else
        if [[ "$file_name" == *.* ]]; then
            file_ext="${file_name##*.}"
        else
            file_ext=""
        fi
    fi
    local file_size=$(stat -f%z "$file_path" 2>/dev/null || stat -c%s "$file_path" 2>/dev/null || echo "0")
    local line_count=$(wc -l < "$file_path" 2>/dev/null || echo "0")
    
    # Detectar tipo de archivo
    local file_type="unknown"
    case "$file_ext" in
        js|mjs|cjs) file_type="javascript" ;;
        ts|tsx) file_type="typescript" ;;
        vue) file_type="vue_component" ;;
        php) file_type="php" ;;
        py) file_type="python" ;;
        json) file_type="json_config" ;;
        md) file_type="markdown" ;;
        html|htm) file_type="html" ;;
        css|scss|sass|less) file_type="stylesheet" ;;
        sh|bash) file_type="shell_script" ;;
        yml|yaml) file_type="yaml_config" ;;
        sql) file_type="sql" ;;
        *) file_type="other" ;;
    esac
    
    # Extraer información según tipo
    local exports=""
    local imports=""
    local functions=""
    local classes=""
    
    case "$file_type" in
        javascript|typescript)
            exports=$(grep -E "^export\s+(default\s+)?(function|class|const|let|var|async)" "$file_path" 2>/dev/null | head -20 || echo "")
            imports=$(grep -E "^import\s+" "$file_path" 2>/dev/null | head -20 || echo "")
            functions=$(grep -E "(function\s+\w+|const\s+\w+\s*=\s*(async\s+)?\(|=>\s*{)" "$file_path" 2>/dev/null | head -30 || echo "")
            classes=$(grep -E "^class\s+\w+" "$file_path" 2>/dev/null | head -10 || echo "")
            ;;
        vue_component)
            exports=$(grep -E "<script|export default|defineComponent" "$file_path" 2>/dev/null | head -10 || echo "")
            imports=$(grep -E "^import\s+" "$file_path" 2>/dev/null | head -20 || echo "")
            ;;
        php)
            exports=$(grep -E "^(class|interface|trait|function)\s+\w+" "$file_path" 2>/dev/null | head -20 || echo "")
            imports=$(grep -E "^(use|namespace)\s+" "$file_path" 2>/dev/null | head -20 || echo "")
            functions=$(grep -E "(public|private|protected)?\s*function\s+\w+" "$file_path" 2>/dev/null | head -30 || echo "")
            classes=$(grep -E "^class\s+\w+" "$file_path" 2>/dev/null | head -10 || echo "")
            ;;
        python)
            exports=$(grep -E "^(def|class|async def)\s+\w+" "$file_path" 2>/dev/null | head -20 || echo "")
            imports=$(grep -E "^(import|from)\s+" "$file_path" 2>/dev/null | head -20 || echo "")
            functions=$(grep -E "^(def|async def)\s+\w+" "$file_path" 2>/dev/null | head -30 || echo "")
            classes=$(grep -E "^class\s+\w+" "$file_path" 2>/dev/null | head -10 || echo "")
            ;;
    esac
    
    # Crear JSON de análisis
    jq -n \
        --arg path "$file_path" \
        --arg name "$file_name" \
        --arg extension "$file_ext" \
        --arg type "$file_type" \
        --argjson size "$file_size" \
        --argjson lines "$line_count" \
        --arg exports "$exports" \
        --arg imports "$imports" \
        --arg functions "$functions" \
        --arg classes "$classes" \
        '{
            path: $path,
            name: $name,
            extension: $extension,
            type: $type,
            size_bytes: $size,
            line_count: $lines,
            exports: ($exports | split("\n") | map(select(. != "")) | .[0:20]),
            imports: ($imports | split("\n") | map(select(. != "")) | .[0:20]),
            functions: ($functions | split("\n") | map(select(. != "")) | .[0:30]),
            classes: ($classes | split("\n") | map(select(. != "")) | .[0:10]),
            analyzed_at: (now | todate)
        }' > "$output_file"
}

# Generar prompt para agente AI
generate_file_prompt() {
    local file_path="$1"
    local analysis_file="$2"
    local language="$3"
    
    local i18n_file="$SCRIPT_DIR/i18n/$language.json"
    local prompt_text=$(jq -r '.prompts.analyze_file' "$i18n_file")
    
    # Leer primeras 100 líneas del archivo
    local file_preview=$(head -100 "$file_path" 2>/dev/null || echo "Unable to read file")
    
    cat << EOF
# Documentation Task

$prompt_text

## File Information
- **Path**: $file_path
- **Name**: $(basename "$file_path")

## Analysis Data
\`\`\`json
$(cat "$analysis_file")
\`\`\`

## File Preview (first 100 lines)
\`\`\`
$file_preview
\`\`\`

## Instructions
1. $(jq -r '.prompts.describe_purpose' "$i18n_file") file
2. $(jq -r '.prompts.list_exports' "$i18n_file")
3. $(jq -r '.prompts.explain_logic' "$i18n_file")

## Output Language
Generate documentation in: **$language**
EOF
}

# Generar documentación básica de archivo
generate_file_doc() {
    local file_path="$1"
    local analysis_file="$2"
    local output_file="$3"
    local language="$4"
    
    local file_name=$(jq -r '.name' "$analysis_file")
    local file_type=$(jq -r '.type' "$analysis_file")
    local line_count=$(jq -r '.line_count' "$analysis_file")
    local file_size=$(jq -r '.size_bytes' "$analysis_file")
    
    local i18n_file="$SCRIPT_DIR/i18n/$language.json"
    local title=$(jq -r '.templates.file_title' "$i18n_file")
    local description=$(jq -r '.docs.description' "$i18n_file")
    local functions_label=$(jq -r '.docs.functions' "$i18n_file")
    local classes_label=$(jq -r '.docs.classes' "$i18n_file")
    local dependencies=$(jq -r '.docs.dependencies' "$i18n_file")
    local last_updated=$(jq -r '.templates.last_updated' "$i18n_file")
    
    cat << EOF > "$output_file"
# $title: $file_name

> $last_updated: $(date '+%Y-%m-%d %H:%M:%S')

## Información General

| Propiedad | Valor |
|-----------|-------|
| **Tipo** | \`$file_type\` |
| **Líneas** | $line_count |
| **Tamaño** | $file_size bytes |

---

## $description

<!-- TODO: AI should complete this section -->
_Pendiente de documentación detallada por el agente AI._

---

## $dependencies (Imports)

$(jq -r '.imports[]' "$analysis_file" 2>/dev/null | while read import; do
    echo "- \`$import\`"
done)

---

## $functions_label

$(jq -r '.functions[]' "$analysis_file" 2>/dev/null | while read func; do
    echo "- \`$func\`"
done)

---

## $classes_label

$(jq -r '.classes[]' "$analysis_file" 2>/dev/null | while read class; do
    echo "- \`$class\`"
done)

---

## Exports

$(jq -r '.exports[]' "$analysis_file" 2>/dev/null | while read export; do
    echo "- \`$export\`"
done)

---

_Documentación generada automáticamente por SuperDoc_
EOF
}
