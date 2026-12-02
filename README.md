# Plataforma de Gestión de Torneos Eliminatorios

Plataforma web para organizar torneos eliminatorios de **8, 16 o 32 participantes**, **parametrizables por deporte**, en modalidad **individual** o **por equipos**. Los participantes avanzan de fase automáticamente según los resultados, hasta definir al campeón.

**Stack:** Python 3.12 + FastAPI · MySQL 8.0 · Docker Compose · Interfaz web en HTML/JavaScript (sin frameworks).

## Requisitos
Solo **Docker Desktop** (con Docker Compose v2). No hace falta instalar Python ni MySQL.

## Cómo ejecutar

```bash
git clone <https://github.com/Acto-21/Proyecto-Final-Bases-de-datos.git> && cd Proyecto-Final-Bases-de-datos
docker compose up -d --build
docker compose ps                # db = healthy, app = running
docker compose logs -f app       # espera "Uvicorn running on http://0.0.0.0:8000"
```

La primera vez, MySQL tarda unos 30–60 s en crear el esquema y sembrar los datos.

| Recurso | URL |
|---|---|
| **Interfaz web** (login, torneos, llaves, equipos…) | http://localhost:8000/ |
| Swagger (documentación y pruebas de la API) | http://localhost:8000/docs |
| Salud API ↔ BD | http://localhost:8000/health |

## Usuarios de prueba

Usuario: `jugadorN` (o `jugadorN@demo.com`) · Contraseña: `ClaveN#`, con N de 1 a 24.

| Usuario | Contraseña | Rol en los datos de prueba |
|---|---|---|
| `jugador1` | `Clave1#` | Creador de los torneos 1, 4 y 5 |
| `jugador2` | `Clave2#` | Creador del torneo 2 |
| `jugador3` | `Clave3#` | Creador del torneo 3 (finalizado) |
| `jugador17` | `Clave17#` | Capitán de "Basket 17" (torneo 5) |
| `jugador21` … `jugador24` | `Clave21#` … `Clave24#` | Sin torneos: sirven para probar inscripciones |

Las contraseñas se guardan **cifradas** (sal + SHA-256) en `usuario.password_hash`; nunca en texto plano.

## Torneos de ejemplo

| ID | Torneo | Deporte | Modalidad | Cupos | Estado |
|---|---|---|---|---|---|
| 1 | Copa Relámpago de Ajedrez | Ajedrez | Individual | 8 | En curso |
| 2 | Liga Universitaria de Fútbol | Fútbol | Por equipos (máx. 5) | 16 | En curso |
| 3 | Open de Tenis de Mesa | Tenis de mesa | Individual | 8 | Finalizado (con campeón) |
| 4 | Torneo Relámpago de Videojuegos | Videojuegos | Individual | 8 | Abierto (5/8) |
| 5 | Copa Basket 3x3 | Baloncesto | Por equipos (máx. 3) | 8 | Abierto (3/8) |

## Flujo de uso desde la interfaz web

1. **Inicio:** al abrir `http://localhost:8000` aparece **Iniciar sesión / Registrarme**. Arriba se muestra el usuario conectado y el botón **Cerrar sesión**.
2. **Crear torneo:** nombre, deporte, modalidad, cupos (8, 16 o 32), máximo de integrantes por equipo, puntos por victoria, puntos por empate y criterio de desempate. El usuario conectado queda como **creador**.
3. **Explorar e inscribirse:** los torneos `ABIERTO` muestran el progreso de inscritos.
   - *Individual:* un clic en **Unirme**.
   - *Por equipos:* crear un equipo (con integrantes) o unirse a uno con cupo.
4. **Iniciar torneo:** el botón se habilita **solo para el creador** y **solo cuando el cupo está completo** (por ejemplo 8/8). Ejecuta `sp_iniciar_torneo`: sortea las semillas y genera todo el cuadro.
5. **Registrar resultados:** el creador anota el marcador en cada partido y el ganador **avanza solo** a la siguiente ronda.
6. **Mis torneos:** muestra los torneos creados o en los que participo, con estado, **ronda actual**, si sigo **activo o eliminado**, el campeón y todos los enfrentamientos por ronda.
7. **Usuarios, Funciones SQL y Auditoría:** CRUD de usuarios, ejecución de las funciones almacenadas y bitácora generada por los triggers.

> Todo lo que expone `/docs` se puede hacer desde la interfaz, porque ambas usan los mismos endpoints.

## Endpoints de la API

| Grupo | Método y ruta | Auth | Descripción |
|---|---|---|---|
| Autenticación | `POST /auth/registro` · `POST /auth/login` | – | Crear cuenta / iniciar sesión (correo o usuario) |
| | `GET /auth/me` | ✔ | Usuario conectado |
| Usuarios | `GET /usuarios` · `GET /usuarios/{id}` | ✔ | Listar o buscar / perfil |
| | `PUT /usuarios/me` · `DELETE /usuarios/me` | ✔ | Actualizar perfil / eliminar cuenta |
| Torneos | `GET /deportes` | – | Deportes ya usados |
| | `POST /torneos` | ✔ | Crear torneo con reglas personalizadas |
| | `GET /torneos` · `GET /torneos/{id}` | – | Listar (filtros `estado`, `q`) / detalle |
| | `GET /mis-torneos` · `GET /torneos/{id}/mi-estado` | ✔ | Mis torneos / mi relación con un torneo |
| | `PUT /torneos/{id}` · `DELETE /torneos/{id}` | ✔ | Renombrar / eliminar (solo creador, torneo abierto) |
| Inscripción y equipos | `POST /torneos/{id}/unirse` | ✔ | Inscribirse (individual) o inscribir un equipo |
| | `DELETE /torneos/{id}/inscripcion` | ✔ | Retirarme o disolver mi equipo |
| | `GET /torneos/{id}/participantes` · `GET /torneos/{id}/equipos` | – | Participantes / equipos con integrantes |
| | `GET /equipos/{id}` · `PUT /equipos/{id}` · `DELETE /equipos/{id}` | –/✔ | Detalle / renombrar / disolver (capitán) |
| | `GET /equipos/{id}/miembros` · `POST /equipos/{id}/miembros` | –/✔ | Listar / agregar integrante o unirme |
| | `DELETE /equipos/{id}/miembros/{id_usuario}` | ✔ | Quitar integrante o salir del equipo |
| Competencia | `POST /torneos/{id}/iniciar` | ✔ | Iniciar (solo creador, cupo completo) |
| | `GET /torneos/{id}/llaves` · `GET /torneos/{id}/posiciones` | – | Cuadro por rondas / tabla de posiciones |
| | `POST /enfrentamientos/{id}/resultado` | ✔ | Registrar resultado (solo creador); el ganador avanza |
| Auditoría | `GET /torneos/{id}/bitacora` · `GET /bitacora` | –/✔ | Eventos generados por triggers |
| Funciones SQL | `GET /funciones/max-valido` · `total-rondas` · `nombre-ronda` · `resolver-ganador` | – | Ejecutan las funciones almacenadas de MySQL |
| Sistema | `GET /health` | – | Estado de la API y la BD |

## Arquitectura

![Arquitectura](docs/Arquitectura.png)

- El cliente solo habla con el contenedor **`app`** (puerto `8000`), que sirve la interfaz web y la API.
- `app` se conecta a MySQL por la **red interna de Docker** con `host="db"` y puerto `3306`.
- **MySQL no publica puertos**: no es accesible desde fuera de Docker.
- `db` tiene un `healthcheck`; `app` arranca solo cuando `db` está `healthy` (`depends_on` con `condition: service_healthy`).
- Los datos viven en el volumen **`db_data`** (`/var/lib/mysql`).
- Los scripts de `sql/` se montan en `/docker-entrypoint-initdb.d` y se ejecutan en orden **solo cuando el volumen está vacío**.
- Ambos servicios usan `restart: unless-stopped`.

## Modelo de datos

![Diagrama ER](docs/Diagrama_er.png)

Nueve tablas en 3FN: `usuario`, `deporte`, `torneo`, `equipo`, `equipo_miembro`, `participante`, `ronda`, `enfrentamiento` y `bitacora_torneo`.

- **`participante`** unifica a quien compite: un usuario (individual) o un equipo. Un `CHECK` obliga a que sea uno u otro.
- Las **reglas del torneo** son datos de la tabla `torneo`, no código: el sistema funciona para cualquier deporte.
- El cuadro se crea completo al iniciar. El partido en la posición *p* alimenta la posición *⌈p/2⌉* de la ronda siguiente.

## Lógica en MySQL

| Archivo | Contenido |
|---|---|
| `sql/01_schema.sql` | 9 tablas con PK, FK, `UNIQUE` y `CHECK` (cupo 8/16/32, un solo tipo de participante) |
| `sql/02_functions.sql` | 4 funciones: `fn_max_valido`, `fn_total_rondas`, `fn_nombre_ronda`, `fn_resolver_ganador` |
| `sql/03_procedures.sql` | 8 procedimientos con transacciones: `sp_crear_torneo`, `sp_unirse_torneo`, `sp_iniciar_torneo`, `sp_registrar_resultado`, `sp_eliminar_torneo`, `sp_agregar_miembro`, `sp_quitar_miembro`, `sp_retirar_inscripcion` |
| `sql/04_views.sql` | 7 vistas: `vw_participantes`, `vw_usuario_participante`, `vw_torneos_resumen`, `vw_llaves`, `vw_posiciones`, `vw_equipos`, `vw_bitacora` |
| `sql/05_triggers.sql` | 4 triggers: `trg_participante_bi`, `trg_enfrentamiento_bu`, `trg_enfrentamiento_au`, `trg_torneo_au_bitacora` |
| `sql/06_seed.sql` | 24 usuarios, 5 deportes y 5 torneos de ejemplo, creados llamando a los procedimientos |

La API delega las reglas de competencia (cupo, inicio, resultado, desempate, avance, eliminación y campeón) a MySQL. Python valida la entrada, autentica y llama a los procedimientos, vistas y funciones.

## Reglas del torneo

- Gana el mayor marcador. En empate decide `criterio_desempate`: `SORTEO`, `PUNTOS_ACUMULADOS` o `SEMILLA`.
- Victoria suma `puntos_victoria`. Un empate de marcador suma `puntos_empate` a ambos.
- Solo el **creador** inicia el torneo y registra resultados.
- El torneo solo puede iniciarse con el cupo completo.
- El perdedor queda `ELIMINADO`. El ganador de la final es `CAMPEON` y el torneo pasa a `FINALIZADO`.

## Persistencia de datos

Los usuarios, contraseñas, torneos, equipos y resultados se guardan en el volumen `db_data`.

| Comando | Efecto sobre los datos |
|---|---|
| `docker compose stop` / `start` | Se conservan |
| `docker compose down` y luego `up -d` | Se conservan |
| `docker compose down -v` | **Borra el volumen** y vuelve a sembrar los datos de prueba |

> Si modificas un archivo de `sql/`, ejecuta una vez `docker compose down -v && docker compose up -d --build`: los scripts solo corren con el volumen vacío.

## Estructura del repositorio

```text
proyecto/
├── docker-compose.yml
├── README.md
├── app/
│   ├── Dockerfile
│   ├── requirements.txt
│   └── src/
│       ├── main.py            # app, errores MySQL -> HTTP, sirve la interfaz
│       ├── database.py        # conexión y helpers (fetch, execute, call_proc)
│       ├── security.py        # hash de contraseñas y JWT
│       ├── schemas.py         # validación de entradas (Pydantic)
│       ├── routes_auth.py     # autenticación y usuarios
│       ├── routes_torneos.py  # torneos, equipos, competencia, auditoría, funciones
│       └── static/index.html  # interfaz web
├── sql/                       # 01_schema … 06_seed
└── docs/
    ├── Diagrama_er.png
    └── Arquitectura.png
```

## Comandos útiles

```bash
docker compose logs -f app                     # logs de la API
docker compose logs db | grep -i error         # errores de inicialización de la BD
docker compose exec db mysql -uroot -prootpass torneos_db   # consola MySQL (solo depuración)
docker compose up -d --build app               # reconstruir solo la API tras cambiar Python
docker compose down -v && docker compose up -d --build      # reinicio total desde cero
```

## Seguridad (alcance académico)

- Consultas parametrizadas contra inyección SQL.
- Autenticación con JWT (HS256, 8 h). El id del usuario sale del token, nunca del cuerpo de la petición.
- Los permisos (creador, capitán) se validan **dentro de los procedimientos**.
- Para producción habría que usar bcrypt o argon2, secretos fuera del `docker-compose.yml` y HTTPS.

## Problemas frecuentes

| Síntoma | Solución |
|---|---|
| La BD no tiene las tablas nuevas | El volumen ya existía: `docker compose down -v && docker compose up -d --build` |
| `app` no conecta con MySQL | Revisa `docker compose ps`: `db` debe estar `healthy`; la app usa `host="db"`, no `localhost` |
| Puerto 8000 ocupado | Cambia `"8000:8000"` por `"8001:8000"` en `docker-compose.yml` |
| Error al iniciar torneo: "El cupo debe estar completo" | Es una regla de negocio: se necesitan todos los cupos inscritos |