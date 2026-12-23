# float-ai

[![tests](https://img.shields.io/github/actions/workflow/status/FloatBatti/float-ai/tests.yml?branch=main&label=tests&logo=github)](https://github.com/FloatBatti/float-ai/actions/workflows/tests.yml)
[![license](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![PowerShell](https://img.shields.io/badge/PowerShell-7.5%2B-blue?logo=powershell&logoColor=white)](https://learn.microsoft.com/powershell/scripting/install/installing-powershell)

[Read in English](README.md)

**Una configuración de Claude Code que puedes llevar a cualquier lado.** float-ai guarda en un repositorio git todo lo que hace que Claude Code trabaje como te gusta (instrucciones, flujo de trabajo, subagentes, skills, plugins, mods, servidores MCP, ajustes) y lo instala en cualquier máquina con un solo comando.

Son archivos de texto y un script de PowerShell, solo para Claude Code. Con Gentle Shell instalado, también ejecuta el instalador propio de Gentle AI, que viene en el paquete de Gentle Shell, y toma de él la edición de Gentle AI para Claude Code (ver [Gentle Shell](#gentle-shell-y-gentle-ai)). Está inspirado en [gentle-ai](https://github.com/Gentleman-Programming/gentle-ai), con el que no tiene relación oficial; [NOTICE](NOTICE) detalla el material que reutiliza.

## Qué incluye

- **Un flujo de trabajo en `CLAUDE.md`.** Las reglas de Gentle AI, tal como su instalador las escribe para Claude Code (con Gentle Shell instalado), y después las propias de float-ai. Con ellas, ODD dimensiona cada tarea, registra las grandes en un documento por funcionalidad, trabaja con los tests primero y cierra cada cambio con una línea de riesgo (Risk). Cuando un cambio toca algo delicado (datos, seguridad, contratos que usan otros, concurrencia, entrega), la revisión basada en recibos de Gentle AI lo controla antes de publicarlo. Las partes largas (cómo hacer esa revisión, delegar y registrar el trabajo grande) quedan en archivos que Claude lee solo cuando corresponde, así una sesión empieza con unos 9.500 tokens de reglas en lugar de 22.000.
- **Subagentes con el modelo que elijas.** El explorador, el ejecutor y el verificador de Gentle Shell para ODD, los lentes de revisión y el refutador de Gentle AI, y los jueces y el corrector de Judgment Day. Elige un preset (equilibrado, rendimiento, económico) o un modelo y un nivel de esfuerzo por agente desde el menú.
- **Tus skills, plugins y mods, reproducibles.** Las skills escritas aquí se guardan en el repositorio. Las skills de terceros se instalan desde sus propios repositorios en un commit fijo, así que solo cambian cuando las actualizas. Los plugins y los marketplaces figuran en un manifiesto.
- **`/inventory`**, un mod que lista todos tus mods, plugins y skills, explica cualquiera de ellos con Haiku, muestra versiones, y busca y aplica actualizaciones de skills.
- **prompt-polish**, un mod con un botón **✦ Mejorar pedido** sobre el cuadro del prompt (y `/refine`) que reescribe un borrador en un prompt claro y estructurado antes de enviarlo, con opción de deshacer (**Deshacer**).
- **delegate**, un mod con un botón **⇢ Delegar…** sobre el cuadro del prompt (y `/delegate`) que escribe el pedido para otro agente (Codex, Copilot o cualquier otro) con lo que la conversación ya sabe. Tú lo corriges y lo copias; no ejecuta nada.
- Estos tres mods hablan español o inglés: el idioma elegido en Claude Code (`language` en su configuración) si hay uno, o si no el de los menús de float-ai. Los mods de otras personas conservan el suyo.
- **`/watch-video`**, un plugin con el que Claude mira un video (un archivo, un enlace o un adjunto de Jira) y responde sobre él. Necesita ffmpeg, que `doctor` revisa, y Python 3.10 o posterior con `faster-whisper` (y `yt-dlp` para los enlaces), que pide el propio plugin.
- **Copias de seguridad y simulación.** Nada se sobrescribe sin hacer antes una copia, y cada cambio se puede previsualizar. float-ai conserva sus 10 copias más recientes y la primera, la de su primera ejecución: los archivos que esa ejecución cambió, tal como estaban antes.

## Cómo funciona el flujo de trabajo: ODD y RDD

Las dos ideas vienen de [gentle-ai](https://github.com/Gentleman-Programming/gentle-ai), creado por Alan Buscaglia ([Gentleman Programming](https://github.com/Gentleman-Programming)). float-ai toma su flujo de trabajo del instalador de Gentle AI, las reglas que escribe en `CLAUDE.md` para Claude Code, y agrega después las propias; copia sus agentes desde Gentle Shell. Sin el instalador, `CLAUDE.md` recibe solo las reglas de float-ai.

### ODD: Organic Driven Development

ODD es la forma en que el agente atiende cada pedido, sin que tengas que pedirle un flujo de trabajo ni un plan. Reemplazó al Spec Driven Development (SDD) anterior de gentle-ai, que recorría las mismas fases de planificación para un arreglo de una línea que para una funcionalidad nueva. Con ODD el esfuerzo se ajusta al pedido:

1. **Autorizar.** Decidir si el pedido es un cambio. Las preguntas, explicaciones, revisiones y planes son de solo lectura.
2. **Explorar.** Leer el código y los requisitos que la decisión necesita, y nada más.
3. **Resolver la incertidumbre.** Hacer una sola pregunta, y solo ante una decisión de producto real; después, esperar la respuesta.
4. **Dimensionar.** Una tarea es pequeña cuando se entiende, no toca nada delicado y se podría terminar solo con el pedido y `git diff`. Si no, es grande. La cantidad de archivos, tests o comandos nunca lo decide.
5. **Registrar, solo en tareas grandes.** Antes del primer cambio, escribir `odd/tasks/<funcionalidad>.md`: tus palabras exactas como especificaciones numeradas, una línea por tarea y un registro de decisiones. Una copia va a la memoria de Engram, para que el trabajo pueda retomarse en otra sesión.
6. **Implementar.** Tests primero cuando un test tiene sentido: un test que falla por cada regla que pediste, un test por cada comando existente que el cambio toca, y la salida de esos comandos comparada antes y después del cambio. Las tareas grandes se confirman en commits de unas 400 líneas cambiadas, en una rama propia.
7. **Cerrar.** Informar lo verificado, cada comprobación que falló o se omitió, el paso siguiente y una línea de riesgo que nombra qué podría salir mal.

### RDD: Receipt-Driven Development

RDD es la revisión de gentle-ai para un cambio terminado. Congela el cambio exacto antes de que nadie lo lea, decide qué tan a fondo revisarlo según su riesgo, admite una sola corrección acotada y nunca hace commit, push ni abre un pull request por ti. La ejecuta el programa propio de Gentle AI, `gentle-ai`, y con Gentle Shell instalado float-ai le da a Claude Code sus reglas, agentes y hooks (ver [Gentle Shell](#gentle-shell-y-gentle-ai)):

- **Cuándo:** las reglas de Gentle AI hacen que el agente evalúe cada cambio terminado (`gentle-ai review assess`); uno de alto riesgo se revisa cuando das tu acuerdo. `/rdd disable` apaga la revisión, `/rdd enable` la vuelve a prender y `/rdd` dice si está prendida (`gentle-ai review mode`).
- **Cómo:** `gentle-ai` congela el cambio, ejecuta un revisor nuevo de Claude Code sin herramientas por cada lente que elige (riesgo, resiliencia, legibilidad, confiabilidad), un refutador para los hallazgos graves y un validador para la única corrección, y guarda sus recibos en `.git/gentle-ai` del repositorio. Sus hooks revisan el estado de la revisión al empezar una sesión y al terminar un turno.
- **Resultado:** aprobado, corrección requerida o escalado. Es información, no un permiso: el commit, el push y el merge siguen siendo decisión tuya.

La skill **Judgment Day** queda para una revisión que pidas por su nombre: dos jueces ciegos leen el mismo cambio, y solo se corrigen los problemas graves, después de preguntarte. Sus jueces y su corrector van con ella: desinstala la skill en **Mods, plugins y skills** y también se van, mientras la revisión automática sigue igual.

## Gentle Shell y Gentle AI

Gentle Shell es el paquete de npm `gentle-pi` (`npm install -g gentle-pi`). `install` lo busca donde npm guarda los paquetes globales (`npm root -g`; `FLOAT_NPM_ROOT` nombra esa carpeta en lugar de preguntarle a npm), o toma la carpeta que nombre `FLOAT_GENTLE_PACKAGE`. `FLOAT_GENTLE_DIR`, opcional, nombra la carpeta de agente de Gentle Shell. Con el paquete:

- El instalador de Gentle AI, `gentle-ai` (el que nombre `FLOAT_GENTLE_AI`, si no el más nuevo que trae el paquete en `.gentle-ai/v<versión>/`, si no un `gentle-ai` en tu PATH), se ejecuta para su edición de Claude Code (`install --agent claude-code --components persona,skills`) en una carpeta de preparación con un HOME propio, nunca en tu carpeta de Claude Code, con su telemetría (`DO_NOT_TRACK=1`) y su autoactualización apagadas, y se detiene si no terminó a los 120 segundos (`FLOAT_GENTLE_AI_TIMEOUT` fija otros segundos). float-ai toma de él la parte de Gentle AI de `CLAUDE.md`, dentro de la sección de float-ai y antes de las reglas propias de float-ai (las secciones que lista `installer.onDemand` en `manifest/gentle.json` van a `~/.claude/float-ai/rules/`, y `CLAUDE.md` dice cuándo Claude debe leer cada archivo, con un permiso para leer esa carpeta sin preguntar; `install` y `doctor` nombran una sección de la lista que Gentle AI ya no escribe, y una con el nombre cambiado queda en `CLAUDE.md`); las skills y los agentes que escribe (`installer` en `manifest/gentle.json`: judgment-day, los lentes de revisión y el refutador, skill-registry y más), tal como los escribió, con el modelo que elegiste; y sus hooks, salvo los de telemetría, cada uno llamando por su ruta completa entre comillas a una copia del `gentle-ai` que se ejecutó, que install guarda en `~/.claude/float-ai/bin/gentle-ai` con la extensión del instalador cuando tiene solo letras y dígitos (`.exe`, `.cmd`, etc.), escrita entera a través de un archivo temporal y de nuevo solo cuando cambia el instalador (hasta que se pueda escribir una primera copia, los hooks llaman al instalador mismo, e install lo dice; un `gentle-ai` encontrado en tu PATH nunca se copia: los hooks lo llaman donde está), así los hooks siguen funcionando cuando Gentle Shell reemplaza su carpeta `.gentle-ai/v<versión>/`; `doctor` avisa cuando el programa de un hook de Gentle AI no está, o cuando los hooks llaman al instalador porque la copia no está, y `export` deja afuera los hooks que nombran la copia o el instalador por su ruta en esta máquina, mientras que un hook tuyo que llama a `gentle-ai` por su nombre se conserva (install lo deja afuera solo cuando ejecuta lo mismo que uno de los hooks de Gentle AI para el mismo evento, así no se ejecuta dos veces). `settings.json` también recibe `DO_NOT_TRACK=1` y `GENTLE_AI_NO_SELF_UPDATE=1` en `env`, así lo que Claude Code ejecuta de él tampoco envía telemetría ni se actualiza solo. Tu modo de permisos, tu estilo de salida, los servidores MCP y el resto de `settings.json` siguen siendo de float-ai. Las reglas de Gentle AI y `/rdd` llaman a `gentle-ai` por su nombre, así que la instalación también lo agrega como comando junto a `float-ai`, salvo que ya tengas un `gentle-ai` propio en el PATH; `doctor` avisa cuando no lo encuentra. Si una versión anterior de Gentle AI o de Gentle Shell dejó su registro en `~/.gentle-ai/state.json`, la instalación escribe en él la versión instalada, con una copia de seguridad antes, porque la revisión de Gentle AI no arranca con una anterior. Una ejecución se conserva mientras no cambien el alcance, la elección del flujo de trabajo, la persona ni el instalador; si cambias uno en el menú, se ejecuta de nuevo. Si el paquete no lo trae, falla, se detiene o escribe algo que float-ai no puede leer, `install` y `doctor` lo dicen, `CLAUDE.md` recibe solo las reglas de float-ai, y el paquete da lo que tiene. Solo para toda la máquina, no para un proyecto.
- La versión propia de Gentle Shell de branch-pr, chained-pr, cognitive-doc-design, comment-writer, issue-creation, judgment-day, skill-creator, skill-improver y work-unit-commits (las que el instalador no escribe), el documento que enlazan, sus agentes de flujo de trabajo (gentle-ai-explore, gentle-ai-verify, gentle-ai-worker) y sus agentes de Judgment Day (cuando el instalador no los escribe) van a Claude Code. Los agentes reciben los nombres de herramientas de Claude Code, en su frontmatter y en su texto, las herramientas de CodeGraph y Engram de los servidores MCP que instala float-ai, y el modelo y el esfuerzo que elegiste; si el texto de uno todavía nombra una herramienta que Claude Code no tiene, aparece un aviso. El verificador corre dos ayudantes del paquete, que `install` nombra en `settings.json` (`env`: `GENTLE_PI_VERIFIER_PREPARER`, `GENTLE_PI_VERIFIER_PROBE_RUNNER`; en un proyecto, `settings.local.json`), como hace Gentle Shell para él; `doctor` revisa que nombren archivos que existen, aunque corra desde una terminal. Los agentes de flujo de trabajo reemplazan a los anteriores odd-explorer, odd-verify y odd-worker de float-ai: `install` los borra después de una copia de respaldo, y el modelo que hayas elegido para uno pasa a su reemplazo. La lista está en `manifest/gentle.json`. Un archivo que agregues dentro de una de esas carpetas de skill se queda: `install` lo nombra y solo lo borra con `-Prune`, después de una copia de respaldo.
- Con `FLOAT_GENTLE_DIR`, las skills del catálogo y los servidores MCP van también a Gentle Shell, salvo engram, que Gentle Shell ya trae; un servidor que ya tenga queda como está. Al actualizar una skill del catálogo también se actualiza la copia de Gentle Shell.

Sin Gentle Shell no se copia nada: lo que copió una instalación anterior se queda, y `install` y `doctor` dicen qué falta. Si tampoco se encuentra el instalador de Gentle AI, dicen en una línea cómo conseguir los dos (`npm install -g gentle-pi`); el resto de la instalación sigue como siempre.

## Primeros pasos

Necesitas [Claude Code](https://code.claude.com/docs/en/setup). El instalador comprueba que tengas git y PowerShell 7.5 o posterior, y en Windows ofrece instalarlos.

**Windows**: ejecuta esto en PowerShell, o descarga [`install.cmd`](install.cmd) y haz doble clic:

```powershell
irm https://raw.githubusercontent.com/FloatBatti/float-ai/main/install.ps1 | iex
```

**macOS y Linux:**

```bash
curl -fsSL https://raw.githubusercontent.com/FloatBatti/float-ai/main/install.sh | bash
```

El instalador clona float-ai en `~/float-ai` (define `FLOAT_AI_HOME` para elegir otra carpeta), agrega el comando `float-ai` a tu PATH y abre el menú. Vuelve a ejecutarlo cuando quieras para actualizar. Para hacerlo a mano:

```powershell
git clone https://github.com/FloatBatti/float-ai
cd float-ai
./float.ps1
```

Cada instalación agrega el comando `float-ai` a tu PATH si falta, sin importar cómo obtuviste float-ai.

Una configuración hecha cuando el kit se llamaba poly o batrix sigue funcionando: install lee tus elecciones de `poly.local.json`, junto a `float.ps1`, hasta guardar `float.local.json` (si clonas de nuevo, copia antes ahí el archivo viejo), toma la sección de `CLAUDE.md` que marcó con `<!-- poly:` (y la vuelve a escribir como `<!-- float:`), cuenta sus copias `poly-<hora>` y los marcadores `.poly-source.json` de sus skills como de float-ai, y borra un comando `poly` o `batrix` cuyo script ya no está.

`float-ai` abre el menú desde cualquier carpeta. Los menús están en inglés o en español: la primera vez eliges uno, y **Idioma / Language** en el menú lo cambia. La consola dibuja en color verdadero; define `NO_COLOR=1` para texto plano. **Configurar** te guía por nueve pasos con las flechas, la barra espaciadora y Enter:

1. **Dónde:** de forma global, para todos los proyectos de esta máquina (`~/.claude`), o solo para el proyecto de la carpeta actual (su carpeta `.claude` y `.mcp.json`, que puedes incluir en el repositorio para que tu equipo tenga la misma configuración).
2. **Persona:** Gentleman (mentor cálido, español rioplatense), Neutral (el mismo mentor, con voz neutra) o ninguna.
3. **Respuestas:** concisas (sin preámbulo ni resúmenes), normales o detalladas.
4. **Componentes:** el flujo de trabajo, los temas, las skills para GitHub Copilot (apagado hasta que lo elijas: `install` copia entonces tus skills elegidas a `~/.copilot/skills`, salvo las de `manifest/copilot.json`, que necesitan Claude Code, y no toca una tuya con el mismo nombre) y cada servidor MCP (memoria Engram, CodeGraph, Context7...).
5. **Permisos:** preguntar antes de usar herramientas (lo predeterminado), o usarlas sin preguntar.
6. **Plugins y mods** para instalar.
7. **Skills** para instalar.
8. **Modelos de los subagentes:** un preset (equilibrado, rendimiento, económico) o un modelo y un nivel de esfuerzo por agente. Cada pantalla explica qué hace el agente, para que sepas dónde conviene un modelo potente.
9. **Resumen:** instalar ahora, previsualizar lo que cambiaría o solo guardar las elecciones.

Tus elecciones se guardan en `float.local.json` (en un proyecto, en su `.claude/float.local.json`). Sin ese archivo, `install` instala todo lo del repositorio. Reinicia Claude Code después de instalar.

**Tus propias reglas en `CLAUDE.md` están a salvo.** float-ai guarda sus reglas entre `<!-- float:start -->` y `<!-- float:end -->` y solo reemplaza esa sección; escribe tus reglas fuera de ella. Si ya tenías un `CLAUDE.md`, la primera instalación pone la sección de float-ai arriba y deja tu texto debajo (además, una copia del archivo va a las copias de seguridad). `doctor` y `export` miran solo la sección de float-ai, así que tus reglas nunca llegan al repositorio.

**Lo que apagaste en Claude Code sigue apagado.** `install` y las actualizaciones prenden solo los plugins y mods que instalan: uno que ya está y que apagaste queda como está, e install lo dice (`claude plugin enable <nombre>` lo vuelve a prender). Para apagar un mod, un plugin o una skill sin desinstalarlos, abre **Mods, plugins y skills** en el menú y elige **Prender o apagar**: lo apagado sigue instalado y no ocupa contexto. Una skill apagada es una entrada en `skillOverrides`, un ajuste del propio Claude Code (en un proyecto, en su `.claude/settings.local.json`, así que es solo para ti). **Desinstalar varios**, en la misma página, saca todos los que marques, después de una última pregunta. Esa página también lista los subagentes y qué usa cada uno: uno tuyo se puede desinstalar ahí, y los de float-ai se quedan mientras algo de aquí los use.

**Dos cosas que vienen de los mods y de Gentle AI.** `skins` y `next-steps` usan la tecla `0`: `/skin compact off` quita el botón de `skins` que la usa. Y Gentle AI guarda un índice de tus skills en una carpeta `.atl/` en cada proyecto: una línea `.atl/` en `~/.config/git/ignore` hace que git no la muestre en ninguno.

Una configuración de proyecto deja fuera lo que Claude Code lee solo de tu carpeta de usuario (temas y opciones de plugins) y las preferencias personales, como tu modelo predeterminado. Su `.claude/settings.json` está pensado para incluirse en el repositorio, así que contiene solo lo que es seguro compartir (permisos sin el modo de permisos, hooks, y plugins de marketplaces de GitHub o git). Tu estilo de salida, tu modo de permisos y los plugins de marketplaces en carpetas locales van a `.claude/settings.local.json`, que Claude Code deja fuera de git (float-ai también agrega ese archivo y `.claude/float.local.json` al `.git/info/exclude` del repositorio cuando todavía no se ignoran; tu `.gitignore` nunca se edita). En `settings.local.json` float-ai solo maneja `permissions.defaultMode`: tus propias entradas de allow y deny se mantienen. Tu carpeta personal nunca se trata como un proyecto: abre float-ai dentro de la carpeta de un proyecto para configurarlo.

Este repositorio también es mi propia configuración: haz un fork para cambiar los valores predeterminados, el catálogo de plugins y skills, o el flujo de trabajo.

## La consola

El menú muestra sus opciones y, al lado, qué hace la que está marcada, en ventanas de al menos 88 columnas; las más angostas mantienen una sola columna. **Revisar**, **Listar todo** y **Ver copias de seguridad** se abren como secciones para recorrer, empezando por la primera que tiene algo para mirar (`RePág` y `AvPág` siguen leyendo en una larga). Las actualizaciones y las eliminaciones quedan en una sola pantalla, que termina con la versión a la que pasó cada una o por qué falló; su registro completo está en `~/.claude/float-ai-update.log`.

## Comandos

| Comando | Qué hace |
| --- | --- |
| `float-ai` o `./float.ps1` | Abre el menú: configurar, cambiar modelos, actualizar float-ai, sus herramientas o sus skills, revisar, listar, ver, actualizar o desinstalar cada mod, plugin y skill, ver las copias de seguridad y optimizar tu `CLAUDE.md`, y cambiar entre la configuración global y la de este proyecto. Su encabezado muestra la rama y el commit de float-ai, el alcance y si float-ai está al día; una ★ marca float-ai, las herramientas o las skills cuando hay algo más nuevo, según una comprobación que el menú ejecuta en segundo plano (`check-updates`). |
| `float-ai help` | Lista todos los comandos, uno por línea. `float-ai help replace`, o `float-ai replace --help`, explica uno con sus opciones y ejemplos. Un comando o una opción que no existe no ejecuta nada y te nombra el más parecido. `-DryRun` se rechaza donde no hay vista previa (`setup`, `models`, `export`, `check-updates`), y un nombre después de un comando que no los admite (`install archify`), en vez de ignorarse. También está en el menú como **Comandos de float-ai**. |
| `float-ai setup` | Va directo a los nueve pasos de configuración. |
| `float-ai upgrade` | Actualiza float-ai (`git pull`) y Gentle Shell (`npm install -g gentle-pi@latest`, si está instalado y npm tiene uno más nuevo), y reinstala los dos con tus elecciones. `-Offline`, `-Project` o `FLOAT_GENTLE_PACKAGE` dejan Gentle Shell como está. También está en el menú como **Actualizar float-ai**. |
| `./float.ps1 models` | Cambia los modelos de los subagentes: un preset, o un modelo y un nivel de esfuerzo por agente. |
| `./float.ps1 install` | Hace que esta máquina coincida con tus elecciones, sin el menú. Copia cada archivo que reemplaza en `~/.claude/backups/` y conserva ahí las 10 copias de float-ai más recientes y la primera. Señala los plugins, servidores MCP y skills que instaló y que el repositorio ya no lista (`doctor` los cuenta como diferencias). `-DryRun` lo previsualiza; `-Prune` además borra los archivos manejados que el repositorio ya no tiene y quita esos plugins, servidores y skills, después de una copia de seguridad; `-SkipPlugins` no toca los plugins. En una terminal, install dibuja una sola pantalla que se actualiza (una barra con el porcentaje, cada sección con su estado y las últimas líneas de lo que hizo) y termina con un recuadro que cuenta lo que cambió, lista cada aviso e indica dónde están las copias de seguridad y el registro completo (`~/.claude/float-ai-install.log`, que solo puede leer tu usuario; los secretos de MCP se ocultan ahí y en pantalla); cuando su salida va a un archivo o a otro programa, muestra el listado de siempre, y `FLOAT_PLAIN=1` lo muestra siempre. Las carpetas de skills que float-ai no instaló, como las tuyas, nunca se borran: `float-ai extras` lista las que tienen un `SKILL.md` y no toca las carpetas sin él. Si `-Prune` no puede quitar una skill o un plugin, install dice por qué, sigue con el resto y termina con código 1. |
| `float-ai backups` | Lista las carpetas de copias de seguridad de float-ai, de la más reciente a la más antigua, con la ruta completa de cada archivo `.md` que contienen (`CLAUDE.md`, estilos de salida, agentes, skills), y marca la primera, que siempre se conserva. También está en el menú, en **CLAUDE.md y copias de seguridad**. |
| `float-ai optimize` | Le pide a Claude (`claude -p`) que diga tu parte de `CLAUDE.md` en menos palabras y que nombre las reglas que contradicen las de float-ai. **Usa el consumo de tu cuenta de Claude**, y lo avisa antes de llamar a Claude. Muestra los cambios en orden y reemplaza tu parte solo si respondes `y`, después de una copia de seguridad; la sección de float-ai nunca cambia. Claude se ejecuta sin herramientas ni servidores MCP, así que solo puede responder. `-DryRun` no llama a nada. También está en el menú, en **CLAUDE.md y copias de seguridad**. |
| `./float.ps1 doctor` | Informa qué difiere entre tus elecciones y esta máquina: archivos, ajustes, servidores MCP, modelos de los subagentes, plugins y herramientas que faltan. En Windows también señala una comilla suelta en tu PATH, que oculta a algunos programas las carpetas que siguen. No cambia nada. |
| `./float.ps1 export` | Trae los cambios de esta máquina de vuelta al repositorio; tus elecciones personales (persona, largo de las respuestas, modo de permisos, modelos, elementos deseleccionados) quedan fuera. Revisa con `git diff` y haz commit. |
| `./float.ps1 list` | Lista todo lo que maneja float-ai y si está instalado aquí. |
| `float-ai tools` | Muestra la versión de cada programa que usa la configuración (Claude Code, CodeGraph, Engram, git, Node.js, ffmpeg) y si hay una más nueva. `float-ai tools codegraph` lo actualiza. También está en el menú como **Actualizar herramientas**, donde marcas cuáles actualizar. Engram lo actualiza Gentle AI con `gentle-ai upgrade engram`; en Windows eso lo cierra en todos los programas que lo tienen abierto, así que aparece sin marcar mientras haya alguno. |
| `float-ai skills` | Muestra cada skill de terceros seleccionada: el commit instalado y si su repositorio tiene uno más nuevo. `float-ai skills archify` instala el commit más nuevo solo para esta máquina: queda guardado en `float.local.json`, así `manifest/skills.json` y tu carpeta de float-ai quedan limpios, hasta que float-ai fije otro commit. También está en el menú como **Actualizar skills**. |
| `float-ai commands` | Lista lo que puedes escribir en Claude Code con una barra en esta máquina: los comandos de los mods (como `/inventory`), el comando `/rdd`, tus skills y las de tus plugins, con lo que hace cada uno. En el menú, **Comandos de Claude**. Un mod registra sus comandos al correr, así que esos salen de `manifest/commands.json`. |
| `float-ai replace` | Deja float-ai en lugar de lo que Claude Code ya tenga en esta máquina, por ejemplo una donde se usó el instalador de Gentle AI. Sin nombres, lista lo que no es de float-ai: las reglas de Gentle AI en `CLAUDE.md` (float-ai también las trae, así que Claude las leería dos veces), sus hooks, skills y agentes, y lo que es tuyo. `float-ai replace gentle` saca lo que dejó el instalador de Gentle AI, `float-ai replace all` saca todo, incluidas tus propias reglas, hooks, permisos, plugins, servidores MCP y skills (tu modelo, tus variables de entorno y otras preferencias se quedan), y con nombres de la lista saca solo esos. Cada uno va antes a las copias de seguridad (un plugin se desinstala y conserva sus datos) y después se instala float-ai con lo que elegiste. `-DryRun` lo muestra sin cambiar nada. En el menú está como **Reemplazar lo que hay**. Después, actualiza con `float-ai upgrade`: `gentle-ai install` y `gentle-ai sync` para Claude Code volverían a poner los archivos propios de Gentle AI. |
| `float-ai extras` | Lista los plugins, servidores MCP y skills (carpetas con un `SKILL.md`) de esta máquina que float-ai no maneja (igual ocupan contexto en cada sesión). `float-ai extras higgsfield skill:mi-skill` los quita: los plugins se desinstalan conservando sus datos, los servidores MCP se quitan después de copiar su archivo y las carpetas de skills se mueven a las copias de seguridad. Lo que se quita también sale del registro de lo que instaló float-ai, así que una carpeta que crees después con ese nombre es tuya y nunca se borra. Un nombre que existe en dos tipos necesita su tipo (`mcp:`, `plugin:`, `skill:`), contando lo que maneja float-ai; los nombres que difieren solo en mayúsculas necesitan el exacto, y cuando float-ai maneja ese nombre (en el tipo escrito, o en cualquier tipo si no se escribió ninguno), ese otro se quita solo con su propio nombre exacto. Las carpetas de la lista `exclude` de `float.json` y las skills que sincroniza la app nunca se listan. `doctor` también los muestra, sin contarlos como diferencias. La página **Mods, plugins y skills** del menú va más allá: lista todo lo instalado, también lo de float-ai, con qué es cada cosa, de quién es y su versión, y lo actualiza o lo desinstala. Al desinstalar algo de float-ai también lo desmarca, así la próxima instalación no lo vuelve a traer. Un plugin se actualiza desde su marketplace y una skill del catálogo desde su repositorio; un servidor MCP, o una skill hecha a mano, no se puede actualizar ahí, y la página lo dice. |
| `./float.ps1 update` | Para quienes mantienen float-ai: mueve los commits fijados en `manifest/skills.json` al más nuevo de cada repositorio y los instala. Revisa con `git diff` y haz commit. |
| `float-ai check-updates` | Guarda en `float.cache.json` qué tiene algo más nuevo entre float-ai, sus herramientas y las skills seleccionadas. El menú lo ejecuta en segundo plano cuando la última respuesta tiene más de 6 horas, así que pocas veces hace falta a mano. `-Offline` consulta solo los repositorios de las skills y deja el resto como lo guardó la última consulta; `FLOAT_NO_UPDATE_CHECK=1` evita que el menú lo ejecute. |
| `float-ai api state` / `float-ai api save` | Para programas que manejan float-ai, como una app de escritorio. `api state` muestra las elecciones actuales, todas las opciones y la última búsqueda de actualizaciones como JSON. `api save <archivo>`, o JSON por la entrada estándar, valida las elecciones y las guarda en `float.local.json`. Los detalles están en el README en inglés. |
| `./float.ps1 link` | Agrega el comando `float-ai` a tu PATH. Cada instalación ya lo hace cuando falta. Termina con código 3 cuando escribió el comando pero su carpeta no está en tu PATH, y muestra la línea que tienes que agregar. |
| `-Project <carpeta>` | Hace que `setup`, `models`, `install`, `doctor`, `list`, `skills` y `extras` trabajen sobre un proyecto en lugar de toda la máquina, por ejemplo `float-ai install -Project .` |
| `/inventory` | Dentro de Claude Code: recorre tus mods, plugins y skills, mira sus versiones, pregúntale a Haiku qué hace uno, y busca y aplica actualizaciones de skills. Teclas: `m` `p` `s` cambian de pestaña, `c` busca actualizaciones, `u` actualiza, `e` explica, `b` vuelve atrás. |
| `/refine <borrador>` | Dentro de Claude Code: reescribe un borrador en un prompt claro y estructurado y lo pone en el cuadro del prompt para que lo revises. El botón **✦ Mejorar pedido** sobre el cuadro hace lo mismo con lo que escribiste; **Deshacer** te devuelve el borrador. |

## Cómo está organizado

| Ruta | Contiene |
| --- | --- |
| `claude/` | Los archivos que se copian en `~/.claude`: las reglas propias de float-ai para `CLAUDE.md`, estilos de salida, temas, el comando `/rdd` y las skills que se mantienen aquí (los subagentes vienen de Gentle Shell y del instalador de Gentle AI). De `commands`, float-ai maneja solo `rdd.md`: tus propios comandos ahí nunca se nombran, se borran ni se exportan. `export` devuelve de `CLAUDE.md` solo las reglas propias de float-ai, nunca la parte de Gentle AI, y no toca los archivos del repositorio bajo `claude/` que ninguna entrada de `claudeFiles` cubre (como otros `commands`) |
| `manifest/copilot.json` | Las skills que quedan afuera de la carpeta de GitHub Copilot, cada una con su motivo |
| `manifest/settings.json` | Permisos, hooks, estilo de salida, plugins, marketplaces y opciones de plugins. `export` nunca trae aquí los hooks de Gentle AI (vienen de su instalador en cada instalación, con la ruta de esta máquina) |
| `manifest/models.json` | Presets de modelos para los subagentes y qué hace cada subagente |
| `manifest/mcp.json` | Servidores MCP. Los secretos nunca se guardan: los valores de `env` y `headers` quedan como `{{SECRET}}` |
| `manifest/skills.json` | Skills de terceros: repositorio, carpeta y commit fijado |
| `manifest/clones.json` | Marketplaces que se mantienen como clones locales de git |
| `manifest/tools.json` | Los programas que la configuración espera: cómo leer su versión, dónde se publica la más nueva y cómo actualizarlos |
| `install.ps1`, `install.sh`, `install.cmd` | Los instaladores de un solo paso |
| `mods/` | Un marketplace de plugins con los mods hechos aquí: `inventory`, `prompt-polish` y `delegate` |
| `lib/` | Las partes de `float.ps1`, que las carga todas antes de hacer nada |
| `locales/` | Traducciones del menú: `es.json` asocia cada texto en inglés con su versión en español |
| `tests/` | Los tests de Pester para `float.ps1`, `run.ps1`, que los ejecuta a la vez, y `Compare-Output.ps1` |
| `float.json` | Qué archivos y ajustes maneja float-ai, y las descripciones que muestra el menú |
| `float.cache.json` | La última comprobación de actualizaciones (`check-updates`). Cualquier actualización desde el menú o la línea de comandos la borra, aunque falle a mitad de camino, porque algo pudo haber cambiado; solo la conserva una actualización de float-ai cuyo pull no puede ejecutarse. Después el menú vuelve a comprobar. No se incluye en el repositorio |
| `float.local.json` | Tus elecciones del menú, y los plugins, servidores MCP y skills que instaló float-ai (`installed`; el primer registro también cuenta los que pide el repositorio y que ya estaban). No se incluye en el repositorio |

Los ajustes se combinan, no se reemplazan: float-ai solo toca las claves listadas en `float.json` y conserva los plugins, marketplaces, permisos y hooks que tengas además de los suyos. `install` vuelve a poner un permiso o un hook propio que falte y quita el que ya no use. Una preferencia que cambiaste o quitaste en Claude Code (estilo de respuesta, modo de permisos, `tui`, canal de actualizaciones, avisos) queda como la dejaste, y `install` lo dice; si vuelves a elegir la personalidad o los permisos en Configurar, se aplican. Las rutas se guardan como `{{HOME}}` y `{{WORKSPACE}}`, así el repositorio funciona con cualquier nombre de usuario y carpeta.

float-ai no maneja credenciales, inicios de sesión, historial de sesiones ni el contenido del `settings.local.json` de un proyecto más allá de lo descrito arriba.

## Tests

Los tests ejecutan `float.ps1` en un entorno aislado: una copia del repositorio, una carpeta de Claude Code simulada y un sustituto del comando `claude`, con un repositorio git local como origen de una skill del catálogo. Nunca usan la red ni tocan tu configuración. Necesitan [Pester](https://pester.dev) 5.5 o posterior:

```powershell
Install-Module Pester -Scope CurrentUser -MinimumVersion 5.5.0
```

```powershell
./tests/run.ps1
```

Eso los ejecuta en grupos a la vez, uno por procesador y 8 como máximo (`-Workers` indica cuántos), y falla cuando uno falla o no se ejecutó. `Invoke-Pester tests` los ejecuta uno tras otro.

GitHub Actions los ejecuta en cada push a `main` y en cada pull request, en Windows, Ubuntu y macOS (`.github/workflows/tests.yml`).

Para comprobar que un cambio deja los comandos existentes como estaban, `tests/Compare-Output.ps1` los ejecuta en un commit base y en tu copia de trabajo, cada uno en su propio entorno aislado, y muestra lo que difiere. Termina con código 1 cuando algo difiere:

```powershell
./tests/Compare-Output.ps1 -Base main
```

## Licencia

float-ai se publica bajo la [licencia MIT](LICENSE). Incluye material de terceros bajo sus propias licencias, listado en [NOTICE](NOTICE).
