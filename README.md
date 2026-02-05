# SuperDoc - Sistema de Documentación Automática

Sistema para analizar proyectos y generar documentación automáticamente.

## Características

- ✅ **Detección de tecnologías**: Detecta lenguajes, frameworks, bases de datos y herramientas
- ✅ **Escaneo de carpetas**: Analiza recursivamente la estructura del proyecto
- ✅ **Sistema de tareas**: Cola de tareas persistente con estados (pending, in_progress, completed, failed)
- ✅ **Multi-idioma**: Soporte para Español (es), English (en), Português (pt)
- ✅ **Ejecución continua**: Puede ejecutarse durante horas hasta completar todas las tareas
- ✅ **Reanudación**: Puede pausarse y reanudarse desde donde quedó

## Requisitos

### Para Bash (Linux/Mac/Git Bash)
- `jq` - Procesador JSON
- `bash` 4.0+

### Para PowerShell (Windows)
- PowerShell 5.1+ (incluido en Windows 10/11)

## Instalación

```bash
# Instalar jq en Ubuntu/Debian
sudo apt install jq

# Instalar jq en Mac
brew install jq

# En Windows, usar la versión PowerShell (superdoc.ps1)
```

## Uso

### Windows (PowerShell)

```powershell
# Ejecutar documentación completa
.\superdoc.ps1 run

# Ver estado actual
.\superdoc.ps1 status

# Reanudar desde última ejecución
.\superdoc.ps1 resume

# Cambiar idioma
.\superdoc.ps1 set-lang en

# Reiniciar sistema
.\superdoc.ps1 init

# Ver ayuda
.\superdoc.ps1 help
```

### Linux/Mac (Bash)

```bash
# Dar permisos de ejecución
chmod +x superdoc.sh
chmod +x scripts/*.sh

# Ejecutar documentación completa
./superdoc.sh run

# Ver estado actual
./superdoc.sh status

# Reanudar desde última ejecución
./superdoc.sh resume

# Cambiar idioma
./superdoc.sh set-lang en

# Reiniciar sistema
./superdoc.sh init
```

## Configuración

Editar `config.json`:

```json
{
  "language": "es",           // Idioma de la documentación
  "project_root": "..",       // Ruta al proyecto
  "output_dir": "./docs",     // Donde se genera la documentación
  "exclude_dirs": [           // Carpetas a ignorar
    "node_modules",
    "vendor",
    ".git"
  ]
}
```

## Estructura de Archivos

```
.superdoc/
├── config.json          # Configuración principal
├── superdoc.sh          # Script principal (Bash)
├── superdoc.ps1         # Script principal (PowerShell)
├── tasks.json           # Cola de tareas (generado)
├── state.json           # Estado actual (generado)
├── agent-prompt.md      # Instrucciones para agente AI
├── README.md            # Este archivo
│
├── i18n/                # Traducciones
│   ├── es.json          # Español
│   ├── en.json          # English
│   └── pt.json          # Português
│
├── scripts/             # Scripts auxiliares (Bash)
│   ├── detect-tech.sh   # Detección de tecnologías
│   ├── scan-folders.sh  # Escaneo de carpetas
│   ├── task-manager.sh  # Gestión de tareas
│   ├── doc-folder.sh    # Documentar carpetas
│   ├── doc-file.sh      # Documentar archivos
│   └── doc-overview.sh  # Generar overview
│
└── docs/                # Documentación generada (output)
    ├── README.md        # Overview del proyecto
    ├── technologies.json # Tecnologías detectadas
    ├── folders/         # Documentación de carpetas
    └── files/           # Documentación de archivos
```

## Flujo de Trabajo

1. **Inicialización**: Lee configuración y prepara el sistema
2. **Detección de tecnologías**: Analiza el proyecto para detectar stack tecnológico
3. **Escaneo**: Recorre todas las carpetas y genera lista de tareas
4. **Procesamiento**: Ejecuta cada tarea en orden de prioridad
5. **Documentación**: Genera archivos .md para cada carpeta/archivo

## Sistema de Tareas

Las tareas tienen los siguientes estados:
- `pending` - Pendiente de procesar
- `in_progress` - En proceso
- `completed` - Completada
- `failed` - Falló (se puede reintentar)

Las tareas se ordenan por prioridad (1 = más alta):
- Prioridad 1: Overview del proyecto
- Prioridad 2: Carpetas principales y archivos raíz
- Prioridad 3+: Subcarpetas (aumenta con la profundidad)

## Integración con Agentes AI

El sistema genera archivos `_prompt.md` con instrucciones para que un agente AI complete la documentación:

1. Lee `tasks.json` para encontrar tareas pendientes
2. Lee el `_prompt.md` correspondiente
3. Analiza el código fuente
4. Genera documentación detallada
5. El sistema marca la tarea como completada

## Comandos Disponibles

| Comando | Descripción |
|---------|-------------|
| `run` | Ejecuta el proceso completo |
| `init` / `reset` | Reinicia el sistema |
| `status` | Muestra estado actual |
| `resume` | Reanuda desde última ejecución |
| `config` | Muestra configuración |
| `set-lang <lang>` | Cambia idioma (es/en/pt) |
| `help` | Muestra ayuda |

## Licencia

Parte del proyecto BoomBang HTML5.
