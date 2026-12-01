# Plataforma de Gestión de Torneos Eliminatorios

Torneos eliminatorios (8, 16 o 32 participantes) **parametrizables por deporte**, individuales o por equipos.
Stack: **Python 3.12 + FastAPI** · **MySQL 8.0** · **Docker Compose**.

## Integrantes
- Persona A — Modelo de datos, funciones y vistas
- Persona B — Procedimientos, triggers y datos de prueba
- Persona C — Docker, API y documentación

## Requisitos
Docker Desktop (con Docker Compose v2). No se necesita instalar Python ni MySQL.

## Cómo ejecutar

```bash
git clone <URL_DEL_REPO> && cd proyecto
docker compose up -d --build
docker compose logs -f app        # espera "Uvicorn running on http://0.0.0.0:8000"
```

| Recurso | URL |
|---|---|
| Interfaz web (torneos, llaves, posiciones) | http://localhost:8000/ |
| Swagger (probar la API en vivo) | http://localhost:8000/docs |
| Salud API ↔ BD | http://localhost:8000/health |

Reiniciar desde cero (borra datos y vuelve a correr los scripts SQL):

```bash
docker compose down -v && docker compose up -d --build
```

## Usuarios de prueba
`jugador1@demo.com` … `jugador16@demo.com` · contraseña `123456`

## Datos de ejemplo
| ID | Torneo | Deporte | Modalidad | Cupo | Estado |
|---|---|---|---|---|---|
| 1 | Copa Relámpago de Ajedrez | Ajedrez | Individual | 8 | En curso |
| 2 | Liga Universitaria de Fútbol | Fútbol | Equipos | 16 | En curso |
| 3 | Open de Tenis de Mesa | Tenis de mesa | Individual | 8 | Finalizado |
| 4 | Torneo Relámpago de Videojuegos | Videojuegos | Individual | 8 | Abierto (5/8) |

## Flujo de uso (Swagger)
1. `POST /auth/login` → copia `access_token` → botón **Authorize** → pega el token.
2. `POST /torneos` → crea un torneo (elige deporte, modalidad, puntos, desempate, cupo).
3. Otros usuarios hacen `POST /torneos/{id}/unirse` hasta completar el cupo.
4. El creador hace `POST /torneos/{id}/iniciar` → se sortea el cuadro.
5. El creador hace `POST /enfrentamientos/{id}/resultado` con `{"puntos1":2,"puntos2":1}` → el ganador avanza solo.
6. `GET /torneos/{id}/llaves` y `/posiciones` muestran el estado en todo momento.

## Endpoints principales
| Método | Ruta | Auth | Descripción |
|---|---|---|---|
| POST | `/auth/registro` · `/auth/login` | – | Cuenta y token |
| GET | `/auth/me` | ✔ | Usuario actual |
| POST | `/torneos` | ✔ | Crear torneo |
| GET | `/torneos` · `/torneos/{id}` | – | Listar / detalle |
| PUT / DELETE | `/torneos/{id}` | ✔ | Renombrar / eliminar (solo abierto) |
| POST | `/torneos/{id}/unirse` | ✔ | Inscribirse (individual o equipo) |
| POST / GET | `/equipos/{id}/miembros` | ✔ / – | Agregar / listar integrantes |
| POST | `/torneos/{id}/iniciar` | ✔ | Sortear y crear cuadro |
| GET | `/torneos/{id}/llaves` · `/posiciones` · `/participantes` | – | Estado del torneo |
| POST | `/enfrentamientos/{id}/resultado` | ✔ | Registrar resultado |

## Arquitectura
`Cliente → app (FastAPI :8000) → db (MySQL, red interna de Docker, host="db")`.
Solo `app` publica puerto; MySQL no es accesible desde fuera. Ver `docs/diagrama_er.md`.

## Estructura de la BD
- `sql/01_schema.sql` — 9 tablas en 3FN
- `sql/02_functions.sql` — 4 funciones (`fn_max_valido`, `fn_total_rondas`, `fn_nombre_ronda`, `fn_resolver_ganador`)
- `sql/03_procedures.sql` — 5 procedimientos con transacciones
- `sql/04_views.sql` — 4 vistas (`vw_participantes`, `vw_torneos_resumen`, `vw_llaves`, `vw_posiciones`)
- `sql/05_triggers.sql` — 4 triggers
- `sql/06_seed.sql` — datos de prueba (8/16 participantes, 4 deportes, 3 estados)

## Reglas del torneo
- Gana el mayor marcador; en empate decide `criterio_desempate` (SORTEO, PUNTOS_ACUMULADOS o SEMILLA).
- Victoria suma `puntos_victoria`; empate de marcador suma `puntos_empate` a ambos.
- Solo el creador inicia el torneo y registra resultados.

## Consultar la BD (opcional, solo depuración)
```bash
docker compose exec db mysql -uroot -prootpass torneos_db
```