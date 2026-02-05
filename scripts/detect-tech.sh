#!/bin/bash
#===============================================================================
# detect-tech.sh - Detección de tecnologías del proyecto
#===============================================================================

run_tech_detection() {
    local project_root="$1"
    local output_file="$2"
    
    local technologies='{"languages":[],"frameworks":[],"databases":[],"tools":[],"package_managers":[]}'
    
    # Detectar lenguajes por extensiones de archivo
    detect_languages() {
        local langs=()
        
        # JavaScript/Node.js
        if find "$project_root" -name "*.js" -o -name "*.mjs" | head -1 | grep -q .; then
            langs+=("JavaScript")
        fi
        
        # TypeScript
        if find "$project_root" -name "*.ts" -o -name "*.tsx" | head -1 | grep -q .; then
            langs+=("TypeScript")
        fi
        
        # PHP
        if find "$project_root" -name "*.php" | head -1 | grep -q .; then
            langs+=("PHP")
        fi
        
        # Python
        if find "$project_root" -name "*.py" | head -1 | grep -q .; then
            langs+=("Python")
        fi
        
        # Vue
        if find "$project_root" -name "*.vue" | head -1 | grep -q .; then
            langs+=("Vue")
        fi
        
        # HTML
        if find "$project_root" -name "*.html" | head -1 | grep -q .; then
            langs+=("HTML")
        fi
        
        # CSS/SCSS
        if find "$project_root" -name "*.css" -o -name "*.scss" -o -name "*.sass" | head -1 | grep -q .; then
            langs+=("CSS")
        fi
        
        printf '%s\n' "${langs[@]}" | jq -R . | jq -s .
    }
    
    # Detectar frameworks
    detect_frameworks() {
        local frameworks=()
        
        # Laravel (PHP)
        if [ -f "$project_root/artisan" ] || find "$project_root" -maxdepth 2 -name "artisan" | head -1 | grep -q .; then
            frameworks+=('{"name":"Laravel","type":"backend","language":"PHP"}')
        fi
        
        # Vue.js
        if grep -rq "vue" "$project_root"/*/package.json 2>/dev/null || [ -f "$project_root/package.json" ] && grep -q "vue" "$project_root/package.json" 2>/dev/null; then
            frameworks+=('{"name":"Vue.js","type":"frontend","language":"JavaScript"}')
        fi
        
        # Vite
        if find "$project_root" -name "vite.config.*" | head -1 | grep -q .; then
            frameworks+=('{"name":"Vite","type":"build-tool","language":"JavaScript"}')
        fi
        
        # Phaser
        if grep -rq "phaser" "$project_root"/*/package.json 2>/dev/null; then
            frameworks+=('{"name":"Phaser","type":"game-engine","language":"JavaScript"}')
        fi
        
        # Express.js
        if grep -rq "express" "$project_root"/*/package.json 2>/dev/null; then
            frameworks+=('{"name":"Express.js","type":"backend","language":"JavaScript"}')
        fi
        
        # Socket.io
        if grep -rq "socket.io" "$project_root"/*/package.json 2>/dev/null; then
            frameworks+=('{"name":"Socket.io","type":"realtime","language":"JavaScript"}')
        fi
        
        # Electron
        if grep -rq "electron" "$project_root"/*/package.json 2>/dev/null; then
            frameworks+=('{"name":"Electron","type":"desktop","language":"JavaScript"}')
        fi
        
        # Backpack (Laravel)
        if grep -rq "backpack" "$project_root"/*/composer.json 2>/dev/null; then
            frameworks+=('{"name":"Backpack","type":"admin-panel","language":"PHP"}')
        fi
        
        printf '%s\n' "${frameworks[@]}" | jq -s '.'
    }
    
    # Detectar bases de datos
    detect_databases() {
        local databases=()
        
        # MySQL/MariaDB
        if grep -rq "mysql\|mariadb" "$project_root"/*/.env* 2>/dev/null || grep -rq "mysql\|mariadb" "$project_root"/.env* 2>/dev/null; then
            databases+=("MySQL/MariaDB")
        fi
        
        # PostgreSQL
        if grep -rq "pgsql\|postgres" "$project_root"/*/.env* 2>/dev/null; then
            databases+=("PostgreSQL")
        fi
        
        # MongoDB
        if grep -rq "mongodb\|mongoose" "$project_root"/*/package.json 2>/dev/null; then
            databases+=("MongoDB")
        fi
        
        # Redis
        if grep -rq "redis" "$project_root"/*/.env* 2>/dev/null || grep -rq "redis" "$project_root"/*/package.json 2>/dev/null; then
            databases+=("Redis")
        fi
        
        # SQLite
        if grep -rq "sqlite" "$project_root"/*/.env* 2>/dev/null; then
            databases+=("SQLite")
        fi
        
        printf '%s\n' "${databases[@]}" | jq -R . | jq -s .
    }
    
    # Detectar herramientas
    detect_tools() {
        local tools=()
        
        # Docker
        if [ -f "$project_root/docker-compose.yml" ] || [ -f "$project_root/docker-compose.yaml" ] || [ -f "$project_root/Dockerfile" ]; then
            tools+=("Docker")
        fi
        
        # Git
        if [ -d "$project_root/.git" ]; then
            tools+=("Git")
        fi
        
        # ESLint
        if find "$project_root" -name ".eslintrc*" -o -name "eslint.config.*" | head -1 | grep -q .; then
            tools+=("ESLint")
        fi
        
        # Prettier
        if find "$project_root" -name ".prettierrc*" | head -1 | grep -q .; then
            tools+=("Prettier")
        fi
        
        # Nginx
        if grep -rq "nginx" "$project_root"/docker* 2>/dev/null; then
            tools+=("Nginx")
        fi
        
        printf '%s\n' "${tools[@]}" | jq -R . | jq -s .
    }
    
    # Detectar package managers
    detect_package_managers() {
        local managers=()
        
        # npm
        if find "$project_root" -name "package-lock.json" | head -1 | grep -q .; then
            managers+=("npm")
        fi
        
        # yarn
        if find "$project_root" -name "yarn.lock" | head -1 | grep -q .; then
            managers+=("Yarn")
        fi
        
        # pnpm
        if find "$project_root" -name "pnpm-lock.yaml" | head -1 | grep -q .; then
            managers+=("pnpm")
        fi
        
        # Composer (PHP)
        if find "$project_root" -name "composer.json" | head -1 | grep -q .; then
            managers+=("Composer")
        fi
        
        # pip (Python)
        if find "$project_root" -name "requirements.txt" -o -name "Pipfile" | head -1 | grep -q .; then
            managers+=("pip")
        fi
        
        printf '%s\n' "${managers[@]}" | jq -R . | jq -s .
    }
    
    # Construir JSON final
    local languages=$(detect_languages)
    local frameworks=$(detect_frameworks)
    local databases=$(detect_databases)
    local tools=$(detect_tools)
    local package_managers=$(detect_package_managers)
    
    jq -n \
        --argjson languages "$languages" \
        --argjson frameworks "$frameworks" \
        --argjson databases "$databases" \
        --argjson tools "$tools" \
        --argjson package_managers "$package_managers" \
        '{
            "detected_at": (now | todate),
            "languages": $languages,
            "frameworks": $frameworks,
            "databases": $databases,
            "tools": $tools,
            "package_managers": $package_managers
        }' > "$output_file"
    
    echo -e "${GREEN}[OK]${NC} Technologies detected and saved to: $output_file"
}
