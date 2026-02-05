#!/bin/bash
#===============================================================================
# doc-overview.sh - Generación de documentación general del proyecto
#===============================================================================

generate_overview() {
    local project_root="$1"
    local output_dir="$2"
    local language="$3"
    
    local output_file="$output_dir/README.md"
    local tech_file="$output_dir/technologies.json"
    local prompt_file="$output_dir/_overview_prompt.md"
    local analysis_file="$output_dir/_overview_analysis.json"
    
    local i18n_file="$SCRIPT_DIR/i18n/$language.json"
    local title=$(jq -r '.templates.overview_title' "$i18n_file")
    local toc=$(jq -r '.templates.table_of_contents' "$i18n_file")
    local structure=$(jq -r '.docs.structure' "$i18n_file")
    local tech_title=$(jq -r '.templates.tech_title' "$i18n_file")
    local last_updated=$(jq -r '.templates.last_updated' "$i18n_file")

    jq -n \
        --arg project_root "$project_root" \
        --arg output_file "$output_file" \
        --arg tech_file "$tech_file" \
        --arg language "$language" \
        '{
            project_root: $project_root,
            output_file: $output_file,
            tech_file: $tech_file,
            language: $language,
            generated_at: (now | todate)
        }' > "$analysis_file"

    cat << EOF > "$prompt_file"
# Documentation Task

Generate a complete project overview in **$language**.

## Project Root
\`$project_root\`

## Technologies File
\`$tech_file\`

## Analysis Data
\`\`\`json
$(cat "$analysis_file")
\`\`\`

## Output File
\`$output_file\`
EOF
    
    # Obtener nombre del proyecto
    local project_name=$(basename "$project_root")
    
    # Generar árbol de directorios
    local dir_tree=$(generate_dir_tree "$project_root" 3)
    
    # Leer tecnologías detectadas
    local languages=""
    local frameworks=""
    local databases=""
    local tools=""
    
    if [ -f "$tech_file" ]; then
        languages=$(jq -r '.languages | join(", ")' "$tech_file" 2>/dev/null || echo "N/A")
        frameworks=$(jq -r '.frameworks | map(.name) | join(", ")' "$tech_file" 2>/dev/null || echo "N/A")
        databases=$(jq -r '.databases | join(", ")' "$tech_file" 2>/dev/null || echo "N/A")
        tools=$(jq -r '.tools | join(", ")' "$tech_file" 2>/dev/null || echo "N/A")
    fi
    
    cat << EOF > "$output_file"
# $title: $project_name

> $last_updated: $(date '+%Y-%m-%d %H:%M:%S')

---

## $toc

1. [Descripción](#descripción)
2. [$tech_title](#tecnologías)
3. [$structure](#estructura-del-proyecto)
4. [Módulos Principales](#módulos-principales)
5. [Instalación](#instalación)
6. [Uso](#uso)

---

## Descripción

<!-- TODO: AI should complete this section based on README.md analysis -->
_Documentación del proyecto $project_name generada automáticamente._

---

## $tech_title

### Lenguajes
$languages

### Frameworks
$frameworks

### Bases de Datos
$databases

### Herramientas
$tools

---

## $structure

\`\`\`
$dir_tree
\`\`\`

---

## Módulos Principales

$(list_main_modules "$project_root")

---

## Instalación

<!-- TODO: Extract from README.md or package.json -->
_Consultar el README.md original del proyecto._

---

## Uso

<!-- TODO: Extract from README.md -->
_Consultar el README.md original del proyecto._

---

## Documentación Detallada

- [📁 Carpetas](./folders/)
- [📄 Archivos](./files/)
- [🔧 Tecnologías](./technologies.json)

---

_Documentación generada automáticamente por SuperDoc v1.0.0_
EOF

    LAST_DOC_OUTPUT_FILE="$output_file"
    LAST_DOC_PROMPT_FILE="$prompt_file"
    LAST_DOC_ANALYSIS_FILE="$analysis_file"

    echo -e "${GREEN}[OK]${NC} Project overview generated: $output_file" >&2
}

# Generar árbol de directorios
generate_dir_tree() {
    local root="$1"
    local max_depth="${2:-3}"
    local prefix="${3:-}"
    local current_depth="${4:-0}"
    
    if [ "$current_depth" -ge "$max_depth" ]; then
        return
    fi
    
    local items=()
    while IFS= read -r item; do
        items+=("$item")
    done < <(ls -1 "$root" 2>/dev/null | grep -vE "^(node_modules|vendor|\.git|storage|logs|dist|build|\.cache)$" | head -20)
    
    local count=${#items[@]}
    local i=0
    
    for item in "${items[@]}"; do
        i=$((i + 1))
        local path="$root/$item"
        local connector="├──"
        local next_prefix="$prefix│   "
        
        if [ "$i" -eq "$count" ]; then
            connector="└──"
            next_prefix="$prefix    "
        fi
        
        if [ -d "$path" ]; then
            echo "${prefix}${connector} 📁 $item/"
            generate_dir_tree "$path" "$max_depth" "$next_prefix" $((current_depth + 1))
        else
            echo "${prefix}${connector} 📄 $item"
        fi
    done
}

# Listar módulos principales
list_main_modules() {
    local root="$1"
    
    for dir in "$root"/*/; do
        if [ -d "$dir" ]; then
            local dirname=$(basename "$dir")
            
            # Excluir directorios comunes
            case "$dirname" in
                node_modules|vendor|.git|storage|logs|dist|build|.cache|.superdoc)
                    continue
                    ;;
            esac
            
            local description=""
            
            # Detectar descripción basada en nombre
            case "$dirname" in
                api) description="API REST del proyecto" ;;
                web) description="Aplicación web principal" ;;
                client) description="Cliente frontend" ;;
                server) description="Servidor/Emulador backend" ;;
                launcher) description="Lanzador de escritorio" ;;
                docker) description="Configuración de Docker" ;;
                doc|docs) description="Documentación" ;;
                config) description="Archivos de configuración" ;;
                public) description="Archivos públicos/estáticos" ;;
                src) description="Código fuente principal" ;;
                tests|test) description="Tests y pruebas" ;;
                *) description="Módulo $dirname" ;;
            esac
            
            echo "### 📁 $dirname"
            echo ""
            echo "$description"
            echo ""
            echo "- [Ver documentación](./folders/$dirname/README.md)"
            echo ""
        fi
    done
}
