# lorzu-claude

Plugin de Claude Code para trabajar con **Lorzu**. Es uno solo para todas las organizaciones: al empezar
le pregunta a Lorzu cómo trabaja la tuya y se ajusta.

| Modo | Quién piensa | Qué hace aquí el plugin |
|---|---|---|
| `full` | Lorzu, con la llave de IA de la organización | Pedidos, confirmación, tareas y entregas |
| `client_model` | El Claude Code de cada persona, por Lorzu | Lo mismo, y además contesta las llamadas al modelo de Lorzu |
| `storage` | El Claude Code de cada persona | Reglas de código y base de conocimiento |

El plugin es opcional: con la conexión agregada a mano (`claude mcp add`) Lorzu funciona igual, sin los
avisos ni los comandos. Si usas el plugin junto con una conexión agregada a mano, esa conexión tiene que
llamarse `lorzu`: con otro nombre, los diálogos y las revisiones de los hooks no corren.

## Qué trae

La conexión (MCP `lorzu`, `https://api.lorzu.com/mcp`) entra con la cuenta de Lorzu de cada persona.

**Comandos**

| Comando | Qué hace |
|---|---|
| `/lorzu:request [qué quieres]` | Hacer un pedido |
| `/lorzu:status` | Ver cómo van tus pedidos; primero, los que te esperan |
| `/lorzu:task` | Tomar la siguiente tarea, programarla y entregarla |
| `/lorzu:pending` | Atender el trabajo pendiente de Lorzu (`client_model`). `/lorzu:serve` es su nombre anterior y sigue funcionando |
| `/lorzu:doctor` | Revisar la instalación, sin cambiar nada |
| `/lorzu:context`, `/lorzu:curate`, `/lorzu:document [foco]` | La base de conocimiento (`storage`) |

**Subagentes**

| Subagente | Qué hace |
|---|---|
| `lorzu-programador` | Programa una tarea tomada, corre las pruebas del repo y la entrega |
| `lorzu-modelo` | Contesta un hilo de llamadas al modelo de Lorzu (`client_model`) |
| `lorzu-arquitecto`, `lorzu-curador`, `lorzu-documentador` | Trabajan con la base; cada uno trae su prompt de Lorzu (`storage`) |

**Hooks**

| Cuándo | Script | Qué hace |
|---|---|---|
| Al empezar | `session-start.sh` | Le pide a Claude que llame `get_workspace` y te avise en una línea si un pedido te espera. No retoma nada solo |
| Después de `get_workspace` | `workspace.sh` | Recuerda el modo 24 horas y le da a Claude las instrucciones de ese modo |
| Antes de `reply` y `confirm` | `person-only.sh` | Un subagente no puede responder ni confirmar por ti. `confirm` siempre te pregunta y muestra las palabras que se envían como tu sí |
| Antes de editar un archivo | `edit-guard.sh` | Si el repo está habilitado en Lorzu, pregunta antes de editar directo |
| Después de editar | `edit-accepted.sh` | Si aceptaste, no vuelve a preguntar en esa sesión para ese repo |
| Después de tomar o entregar una tarea | `task-state.sh` | Mientras se programa una tarea de Lorzu (2 horas), la pregunta anterior no sale |
| Antes de `submit_task` | `delivery-check.sh` | Detiene una entrega que parece agregar una llave o contraseña y dice en qué archivo, nunca el valor. Si es una falsa alarma, al entregar lo mismo otra vez te pregunta |
| Al terminar | `stop.sh` | Solo en `storage`: si el repo cambió, pide una vez por cambio anotar lo que valga la pena |

Los hooks no usan red ni tokens y no necesitan `jq`. Guardan solo modos, sí/no, horas y huellas en
`${CLAUDE_PLUGIN_DATA}` (o `${TMPDIR}/lorzu-claude`): nunca títulos, mensajes ni secretos. Si falta un
dato, venció o está dañado, no preguntan ni bloquean nada.

**Lo que no son.** Los avisos son una ayuda, no un control de seguridad: `edit-guard.sh` ve las
herramientas de edición, no los cambios hechos desde la terminal, y `delivery-check.sh` reconoce
formatos comunes de llaves, no todas. Lorzu revisa cada entrega de todas formas.

## Modo `client_model`: tu Claude Code es el modelo de Lorzu

Lorzu no tiene modelo propio: el Claude Code de la persona responde sus llamadas con `next_model_call` y
`submit_model_result`. `/lorzu:pending` explica el ciclo. La conversación principal coordina y le pasa
cada paso a un subagente del nivel que Lorzu recomienda (`high` → Opus, `medium` → Sonnet, `light` →
Haiku); quien revisa una entrega es siempre un subagente nuevo, nunca el que programó. Es una
recomendación: sin subagentes o sin ese modelo, todo sigue igual.

El trabajo de fondo (ordenar la base, documentar, aprender de los cambios integrados) lo puede atender
**cualquier miembro**. El plugin lo anuncia, como mucho una vez cada 30 minutos por repo, y solo se
atiende si la persona dice que sí.

## Instalar

En Claude Code:

```
/plugin marketplace add ligboc/lorzu-claude
/plugin install lorzu@lorzu
```

Luego `/mcp` → `lorzu` → autenticar (abre Lorzu en el navegador para aprobar el acceso de la
organización). `/lorzu:doctor` revisa que todo quedó bien.

## Actualizar

```
/plugin marketplace update lorzu
```

y luego actualizar `lorzu` en `/plugin`. `/lorzu:doctor` compara tu versión con la última publicada. La
1.0 necesita un Lorzu que ofrezca `get_workspace`; con uno anterior no se rompe nada, pero el plugin no
sabe el modo y solo da instrucciones neutras.

## Quién puede qué

- Todos los miembros: contexto, briefs, buscar, leer y anotar.
- Owner y admin (`kb.curate`): curar. Sus notas con `ref` de la rama por defecto, verificadas
  contra GitHub, quedan como hechos del código (conceptos estables); el resto, en borrador.
- Owner y admin (`kb.export`): exportar la base (desde la web de Lorzu).

## Por comprobar a mano: el diálogo de confirmación

`person-only.sh` y `edit-guard.sh` le piden a Claude Code que pregunte. Las pruebas comprueban lo que
responden los hooks, no el diálogo. **Nada de esta lista se ha verificado todavía.** Con un pedido de
prueba, en cada modo de permisos:

| Modo de permisos | `confirm` muestra el diálogo con tus palabras | Editar un repo habilitado pregunta una sola vez |
|---|---|---|
| `default` | [ ] sin verificar | [ ] sin verificar |
| `acceptEdits` | [ ] sin verificar | [ ] sin verificar |
| `auto` | [ ] sin verificar | [ ] sin verificar |
| `bypassPermissions` | [ ] sin verificar | [ ] sin verificar |
| `claude -p` (sin nadie que conteste) | [ ] sin verificar: se espera que se niegue | [ ] sin verificar: se espera que se niegue |

También: rechazar el diálogo no confirma nada, y un subagente que llama `confirm` recibe el rechazo.

## Desarrollo

```
test/hooks_test.sh                 # hooks, sin red (necesita git y jq)
claude plugin validate .           # marketplace
claude plugin validate plugins/lorzu
```

Para probar contra un Lorzu local, cambia la URL en `plugins/lorzu/.mcp.json` (sin commitear) y
`claude --plugin-dir plugins/lorzu`.

<!-- lorzu:start -->
## El proyecto en breve

`lorzu-claude` es el complemento de Claude Code de **Lorzu**, que convierte un pedido de negocio en
tareas técnicas y en un cambio listo para revisar en GitHub. Aquí no hay servidor ni código que
compilar: son instrucciones en Markdown y unos hooks de shell. El trabajo central lo hace el servicio de Lorzu.

- **Instalar:** los pasos de [Instalar](#instalar).
- **Correr desde esta carpeta:** `claude --plugin-dir plugins/lorzu`.
- **Probar:** `test/hooks_test.sh` (necesita `git` y `jq`), `claude plugin validate .` y
  `claude plugin validate plugins/lorzu`.

`.claude-plugin/marketplace.json` publica el plugin que vive en `plugins/lorzu`: `commands/` son los
comandos `/lorzu:*`, `agents/` los subagentes, `hooks/` los avisos y las preguntas a la persona,
`scripts/` y `guides/` el trabajo con la carpeta, y `.mcp.json` la conexión con Lorzu.

**Sin GitHub vinculado** (desde la 1.1.0). Cuando Lorzu dice que la organización trabaja con la carpeta,
los pedidos usan los repos de la carpeta donde está abierto Claude Code. Si hay varios y no es claro de
cuáles se habla, pregunta.

- **El código.** Cuando Lorzu lo pide, le envía una copia temporal de los repos elegidos: solo archivos con
  commit. Te dice cuáles envía y si tienes cambios sin commit que Lorzu no verá.
- **La entrega.** La tarea se programa en un worktree aparte, sin tocar tu rama ni tus cambios. Después de la
  revisión, sube esa rama y abre el pull request con tu propio acceso (`git` y `gh`), solo si es el mismo
  cambio que se revisó. Nunca integra ni fuerza, y tu acceso a GitHub no se envía a Lorzu.
- **Antes de subir**, busca llaves y contraseñas en todos los commits que se van a publicar, también en los de
  merge. Si encuentra algo, o no pudo leerlos todos, se detiene y no publica nada.
- **Si no se puede publicar** (sin permiso, sin `gh` o fuera de GitHub), el cambio queda en su rama, en tu
  computador, y te dice dónde y qué pedir.
- **Lo que se guarda.** Por cada tarea, el commit base y huellas de la rama y del parche. La llave de un solo
  uso con la que se envía el código no va en comandos ni en el estado del plugin. Sí queda en la
  conversación donde Lorzu la entregó y en el registro que Claude Code guarda de ella: vence a los 15 minutos.

**Pedidos grandes** (desde la 1.2.0). Lorzu propone un plan por fases y construye una a la vez: confirmas el plan y
después cada fase, cuando la anterior ya se integró. Si una entrega sale demasiado grande, el subagente entrega
una primera parte y lo que falta queda como la fase siguiente. Con cada entrega van las comprobaciones que
se corrieron, también las que fallaron.

```mermaid
flowchart LR
  P[Persona] --> C[Conversación principal]
  H[Hooks] -. avisos .-> C
  C --> S[Subagentes]
  C -->|MCP| L[Lorzu]
  S -->|MCP| L
  C -. sin GitHub vinculado .-> K[Scripts]
  K -->|copia del código| L
  K -->|rama y pull request| G[GitHub]
```
<!-- lorzu:end -->
