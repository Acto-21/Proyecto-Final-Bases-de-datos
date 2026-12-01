from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query

from src.database import call_proc, execute, fetch_all, fetch_one
from src.schemas import (EquipoUpdate, MiembroIn, ResultadoIn, TorneoIn,
                         TorneoUpdate, UnirseIn)
from src.security import current_user_id

router = APIRouter()

T_TORNEOS = "Torneos"
T_INSCRIPCION = "Inscripción y equipos"
T_COMPETENCIA = "Competencia"
T_AUDITORIA = "Auditoría"
T_FUNCIONES = "Funciones SQL"


# ------------------------------------------------------------------ utilidades
def _torneo_o_404(id_torneo: int):
    t = fetch_one("SELECT * FROM vw_torneos_resumen WHERE id_torneo=%s", (id_torneo,))
    if not t:
        raise HTTPException(404, "Torneo no encontrado")
    return t


def _buscar_usuario(identificador: str):
    ident = identificador.strip().lower()
    u = fetch_one("SELECT id_usuario, nombre FROM usuario WHERE username=%s OR email=%s", (ident, ident))
    if not u:
        raise HTTPException(404, f"No existe el usuario '{identificador}'")
    return u


def _equipo_o_404(id_equipo: int):
    e = fetch_one("SELECT * FROM vw_equipos WHERE id_equipo=%s", (id_equipo,))
    if not e:
        raise HTTPException(404, "Equipo no encontrado")
    return e


# ------------------------------------------------------------------ Deportes
@router.get("/deportes", tags=[T_TORNEOS], summary="Catálogo de deportes ya usados")
def deportes():
    return fetch_all("SELECT id_deporte, nombre FROM deporte ORDER BY nombre")


# ------------------------------------------------------------------ CRUD de torneos
@router.post("/torneos", status_code=201, tags=[T_TORNEOS],
             summary="Crear torneo (el usuario conectado queda como creador)")
def crear_torneo(body: TorneoIn, uid: int = Depends(current_user_id)):
    if body.modalidad == "INDIVIDUAL":
        max_int = 1
    else:
        max_int = body.max_integrantes
        if max_int < 2:
            raise HTTPException(400, "En modalidad por equipos cada equipo debe admitir al menos 2 integrantes")
    res = call_proc("sp_crear_torneo", [
        body.nombre, body.deporte, body.modalidad, body.max_participantes, max_int,
        body.puntos_victoria, body.puntos_empate, body.criterio_desempate, uid, None])
    return {"id_torneo": res[9], "mensaje": "Torneo creado"}


@router.get("/torneos", tags=[T_TORNEOS], summary="Listar torneos (filtros: estado, texto)")
def listar_torneos(estado: Optional[str] = None, q: Optional[str] = None):
    sql = "SELECT * FROM vw_torneos_resumen WHERE 1=1"
    params = []
    if estado:
        sql += " AND estado=%s"
        params.append(estado.upper())
    if q:
        sql += " AND (nombre LIKE %s OR deporte LIKE %s)"
        params += [f"%{q}%", f"%{q}%"]
    sql += " ORDER BY id_torneo DESC"
    return fetch_all(sql, tuple(params))


@router.get("/mis-torneos", tags=[T_TORNEOS], summary="Torneos que creé o en los que participo")
def mis_torneos(uid: int = Depends(current_user_id)):
    return fetch_all("""
        SELECT t.*,
               (t.id_creador = %s)       AS soy_creador,
               vp.id_participante        AS mi_id_participante,
               vp.nombre                 AS mi_participante,
               vp.estado                 AS mi_estado
          FROM vw_torneos_resumen t
          LEFT JOIN vw_usuario_participante up ON up.id_torneo = t.id_torneo AND up.id_usuario = %s
          LEFT JOIN vw_participantes vp        ON vp.id_participante = up.id_participante
         WHERE t.id_creador = %s OR up.id_usuario IS NOT NULL
         ORDER BY t.id_torneo DESC""", (uid, uid, uid))


@router.get("/torneos/{id_torneo}", tags=[T_TORNEOS], summary="Detalle de un torneo")
def detalle_torneo(id_torneo: int):
    return _torneo_o_404(id_torneo)


@router.put("/torneos/{id_torneo}", tags=[T_TORNEOS],
            summary="Renombrar torneo (solo creador y torneo abierto)")
def renombrar_torneo(id_torneo: int, body: TorneoUpdate, uid: int = Depends(current_user_id)):
    t = _torneo_o_404(id_torneo)
    if t["id_creador"] != uid:
        raise HTTPException(403, "Solo el creador puede modificar el torneo")
    if t["estado"] != "ABIERTO":
        raise HTTPException(400, "Solo se puede renombrar un torneo abierto")
    execute("UPDATE torneo SET nombre=%s WHERE id_torneo=%s", (body.nombre, id_torneo))
    return {"mensaje": "Torneo actualizado"}


@router.delete("/torneos/{id_torneo}", tags=[T_TORNEOS], summary="Eliminar torneo abierto")
def eliminar_torneo(id_torneo: int, uid: int = Depends(current_user_id)):
    call_proc("sp_eliminar_torneo", [id_torneo, uid])
    return {"mensaje": "Torneo eliminado"}


@router.get("/torneos/{id_torneo}/mi-estado", tags=[T_TORNEOS],
            summary="Mi relación con el torneo (creador, inscrito, equipo, estado)")
def mi_estado(id_torneo: int, uid: int = Depends(current_user_id)):
    t = _torneo_o_404(id_torneo)
    p = fetch_one("""SELECT vp.id_participante, vp.nombre, vp.estado
                       FROM vw_usuario_participante up
                       JOIN vw_participantes vp ON vp.id_participante = up.id_participante
                      WHERE up.id_torneo=%s AND up.id_usuario=%s""", (id_torneo, uid))
    eq = fetch_one("""SELECT e.id_equipo, e.nombre, e.id_capitan
                        FROM equipo_miembro m JOIN equipo e ON e.id_equipo = m.id_equipo
                       WHERE e.id_torneo=%s AND m.id_usuario=%s""", (id_torneo, uid))
    return {"soy_creador": t["id_creador"] == uid, "inscrito": p is not None,
            "participante": p, "equipo": eq,
            "soy_capitan": bool(eq and eq["id_capitan"] == uid)}


# ------------------------------------------------------------------ Inscripción
@router.post("/torneos/{id_torneo}/unirse", status_code=201, tags=[T_INSCRIPCION],
             summary="Unirse (individual) o inscribir un equipo con sus integrantes")
def unirse(id_torneo: int, body: UnirseIn, uid: int = Depends(current_user_id)):
    t = _torneo_o_404(id_torneo)
    ids = []
    if t["modalidad"] == "EQUIPO":
        for ident in body.integrantes:
            if not ident.strip():
                continue
            u = _buscar_usuario(ident)
            if u["id_usuario"] != uid and u["id_usuario"] not in ids:
                ids.append(u["id_usuario"])
        if 1 + len(ids) > t["max_integrantes"]:
            raise HTTPException(400, f"Cada equipo admite máximo {t['max_integrantes']} integrantes (contándote)")

    res = call_proc("sp_unirse_torneo", [id_torneo, uid, body.nombre_equipo, None])
    id_participante = res[3]

    if ids:
        id_equipo = fetch_one("SELECT id_equipo FROM participante WHERE id_participante=%s",
                              (id_participante,))["id_equipo"]
        try:
            for mid in ids:
                call_proc("sp_agregar_miembro", [id_equipo, uid, mid])
        except Exception:
            # Si falla un integrante se deshace toda la inscripción del equipo
            call_proc("sp_retirar_inscripcion", [id_torneo, uid])
            raise
    return {"id_participante": id_participante, "mensaje": "Inscripción exitosa"}


@router.delete("/torneos/{id_torneo}/inscripcion", tags=[T_INSCRIPCION],
               summary="Retirar mi inscripción (individual) o disolver mi equipo (capitán)")
def retirar_inscripcion(id_torneo: int, uid: int = Depends(current_user_id)):
    call_proc("sp_retirar_inscripcion", [id_torneo, uid])
    return {"mensaje": "Inscripción retirada"}


@router.get("/torneos/{id_torneo}/participantes", tags=[T_INSCRIPCION], summary="Participantes del torneo")
def participantes(id_torneo: int):
    _torneo_o_404(id_torneo)
    return fetch_all("SELECT * FROM vw_participantes WHERE id_torneo=%s ORDER BY id_participante",
                     (id_torneo,))


@router.get("/torneos/{id_torneo}/equipos", tags=[T_INSCRIPCION],
            summary="Equipos del torneo con sus integrantes")
def equipos_torneo(id_torneo: int):
    _torneo_o_404(id_torneo)
    eqs = fetch_all("SELECT * FROM vw_equipos WHERE id_torneo=%s ORDER BY id_equipo", (id_torneo,))
    miembros = fetch_all("""SELECT m.id_equipo, u.id_usuario, u.nombre, u.username
                              FROM equipo_miembro m
                              JOIN usuario u ON u.id_usuario = m.id_usuario
                              JOIN equipo  e ON e.id_equipo  = m.id_equipo
                             WHERE e.id_torneo=%s ORDER BY m.fecha_ingreso, u.id_usuario""", (id_torneo,))
    for e in eqs:
        e["miembros"] = [m for m in miembros if m["id_equipo"] == e["id_equipo"]]
    return eqs


@router.get("/equipos/{id_equipo}", tags=[T_INSCRIPCION], summary="Detalle de un equipo")
def detalle_equipo(id_equipo: int):
    e = _equipo_o_404(id_equipo)
    e["miembros"] = fetch_all("""SELECT u.id_usuario, u.nombre, u.username
                                   FROM equipo_miembro m JOIN usuario u ON u.id_usuario = m.id_usuario
                                  WHERE m.id_equipo=%s""", (id_equipo,))
    return e


@router.put("/equipos/{id_equipo}", tags=[T_INSCRIPCION],
            summary="Renombrar equipo (capitán, torneo abierto)")
def renombrar_equipo(id_equipo: int, body: EquipoUpdate, uid: int = Depends(current_user_id)):
    e = _equipo_o_404(id_equipo)
    t = _torneo_o_404(e["id_torneo"])
    if e["id_capitan"] != uid:
        raise HTTPException(403, "Solo el capitán puede renombrar el equipo")
    if t["estado"] != "ABIERTO":
        raise HTTPException(400, "El torneo ya no admite cambios en los equipos")
    execute("UPDATE equipo SET nombre=%s WHERE id_equipo=%s", (body.nombre.strip(), id_equipo))
    return {"mensaje": "Equipo actualizado"}


@router.delete("/equipos/{id_equipo}", tags=[T_INSCRIPCION],
               summary="Disolver equipo (capitán, torneo abierto)")
def disolver_equipo(id_equipo: int, uid: int = Depends(current_user_id)):
    e = _equipo_o_404(id_equipo)
    if e["id_capitan"] != uid:
        raise HTTPException(403, "Solo el capitán puede disolver el equipo")
    call_proc("sp_retirar_inscripcion", [e["id_torneo"], uid])
    return {"mensaje": "Equipo disuelto"}


@router.get("/equipos/{id_equipo}/miembros", tags=[T_INSCRIPCION], summary="Integrantes de un equipo")
def miembros(id_equipo: int):
    _equipo_o_404(id_equipo)
    return fetch_all("""SELECT u.id_usuario, u.nombre, u.username
                          FROM equipo_miembro m JOIN usuario u ON u.id_usuario = m.id_usuario
                         WHERE m.id_equipo=%s""", (id_equipo,))


@router.post("/equipos/{id_equipo}/miembros", status_code=201, tags=[T_INSCRIPCION],
             summary="Agregar un integrante (capitán) o unirme yo mismo si hay cupo")
def agregar_miembro(id_equipo: int, body: MiembroIn, uid: int = Depends(current_user_id)):
    _equipo_o_404(id_equipo)
    if body.identificador and body.identificador.strip():
        destino = _buscar_usuario(body.identificador)["id_usuario"]
    else:
        destino = uid
    call_proc("sp_agregar_miembro", [id_equipo, uid, destino])
    return {"mensaje": "Integrante agregado"}


@router.delete("/equipos/{id_equipo}/miembros/{id_usuario}", tags=[T_INSCRIPCION],
               summary="Quitar un integrante (capitán) o salir del equipo")
def quitar_miembro(id_equipo: int, id_usuario: int, uid: int = Depends(current_user_id)):
    _equipo_o_404(id_equipo)
    call_proc("sp_quitar_miembro", [id_equipo, uid, id_usuario])
    return {"mensaje": "Integrante retirado"}


# ------------------------------------------------------------------ Competencia
@router.post("/torneos/{id_torneo}/iniciar", tags=[T_COMPETENCIA],
             summary="Iniciar torneo (solo el creador, con cupos completos)")
def iniciar(id_torneo: int, uid: int = Depends(current_user_id)):
    call_proc("sp_iniciar_torneo", [id_torneo, uid])
    return {"mensaje": "Torneo iniciado", "torneo": _torneo_o_404(id_torneo)}


@router.get("/torneos/{id_torneo}/llaves", tags=[T_COMPETENCIA], summary="Cuadro completo agrupado por ronda")
def llaves(id_torneo: int):
    t = _torneo_o_404(id_torneo)
    rows = fetch_all("SELECT * FROM vw_llaves WHERE id_torneo=%s ORDER BY ronda, posicion", (id_torneo,))
    rondas = {}
    for r in rows:
        g = rondas.setdefault(r["ronda"], {"numero": r["ronda"], "fase": r["fase"], "enfrentamientos": []})
        g["enfrentamientos"].append(r)
    return {"torneo": t, "rondas": list(rondas.values())}


@router.get("/torneos/{id_torneo}/posiciones", tags=[T_COMPETENCIA], summary="Tabla de posiciones")
def posiciones(id_torneo: int):
    _torneo_o_404(id_torneo)
    return fetch_all("""SELECT * FROM vw_posiciones WHERE id_torneo=%s
                         ORDER BY ronda_alcanzada DESC, puntos_acumulados DESC, nombre""", (id_torneo,))


@router.post("/enfrentamientos/{id_enfrentamiento}/resultado", tags=[T_COMPETENCIA],
             summary="Registrar resultado (solo el creador). El ganador avanza automáticamente")
def registrar_resultado(id_enfrentamiento: int, body: ResultadoIn, uid: int = Depends(current_user_id)):
    call_proc("sp_registrar_resultado", [id_enfrentamiento, uid, body.puntos1, body.puntos2])
    partido = fetch_one("SELECT * FROM vw_llaves WHERE id_enfrentamiento=%s", (id_enfrentamiento,))
    return {"mensaje": "Resultado registrado", "enfrentamiento": partido,
            "torneo": _torneo_o_404(partido["id_torneo"])}


# ------------------------------------------------------------------ Auditoría (alimentada por triggers)
@router.get("/torneos/{id_torneo}/bitacora", tags=[T_AUDITORIA], summary="Bitácora de un torneo")
def bitacora_torneo(id_torneo: int):
    _torneo_o_404(id_torneo)
    return fetch_all("SELECT * FROM vw_bitacora WHERE id_torneo=%s ORDER BY id_bitacora DESC", (id_torneo,))


@router.get("/bitacora", tags=[T_AUDITORIA], summary="Bitácora general (más recientes primero)")
def bitacora(id_torneo: Optional[int] = None, limite: int = Query(100, ge=1, le=500),
             uid: int = Depends(current_user_id)):
    if id_torneo:
        return fetch_all("SELECT * FROM vw_bitacora WHERE id_torneo=%s ORDER BY id_bitacora DESC LIMIT %s",
                         (id_torneo, limite))
    return fetch_all("SELECT * FROM vw_bitacora ORDER BY id_bitacora DESC LIMIT %s", (limite,))


# ------------------------------------------------------------------ Funciones almacenadas
@router.get("/funciones/max-valido", tags=[T_FUNCIONES], summary="fn_max_valido(n)")
def f_max_valido(n: int):
    r = fetch_one("SELECT fn_max_valido(%s) AS r", (n,))
    return {"funcion": "fn_max_valido", "entrada": {"n": n}, "resultado": bool(r["r"])}


@router.get("/funciones/total-rondas", tags=[T_FUNCIONES], summary="fn_total_rondas(n)")
def f_total_rondas(n: int = Query(ge=2)):
    r = fetch_one("SELECT fn_total_rondas(%s) AS r", (n,))
    return {"funcion": "fn_total_rondas", "entrada": {"n": n}, "resultado": r["r"]}


@router.get("/funciones/nombre-ronda", tags=[T_FUNCIONES], summary="fn_nombre_ronda(participantes)")
def f_nombre_ronda(participantes: int = Query(ge=2)):
    r = fetch_one("SELECT fn_nombre_ronda(%s) AS r", (participantes,))
    return {"funcion": "fn_nombre_ronda", "entrada": {"participantes": participantes}, "resultado": r["r"]}


@router.get("/funciones/resolver-ganador", tags=[T_FUNCIONES],
            summary="fn_resolver_ganador(torneo, p1, p2, pts1, pts2): simula quién avanzaría")
def f_resolver_ganador(id_torneo: int, id1: int, id2: int, pts1: int = Query(ge=0), pts2: int = Query(ge=0)):
    ok = fetch_all("SELECT id_participante FROM participante WHERE id_torneo=%s AND id_participante IN (%s, %s)",
                   (id_torneo, id1, id2))
    if id1 == id2 or len(ok) != 2:
        raise HTTPException(400, "id1 e id2 deben ser dos participantes distintos de ese torneo")
    r = fetch_one("SELECT fn_resolver_ganador(%s,%s,%s,%s,%s) AS g", (id_torneo, id1, id2, pts1, pts2))
    n = fetch_one("SELECT nombre FROM vw_participantes WHERE id_participante=%s", (r["g"],))
    return {"funcion": "fn_resolver_ganador",
            "entrada": {"id_torneo": id_torneo, "id1": id1, "id2": id2, "pts1": pts1, "pts2": pts2},
            "resultado": {"id_ganador": r["g"], "nombre": n["nombre"] if n else None}}