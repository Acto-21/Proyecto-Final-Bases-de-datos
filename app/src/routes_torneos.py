from typing import Optional

from fastapi import APIRouter, Depends, HTTPException

from src.database import call_proc, execute, fetch_all, fetch_one
from src.schemas import MiembroIn, ResultadoIn, TorneoIn, TorneoUpdate, UnirseIn
from src.security import current_user_id

router = APIRouter(tags=["Torneos"])


def _torneo_o_404(id_torneo: int):
    t = fetch_one("SELECT * FROM vw_torneos_resumen WHERE id_torneo=%s", (id_torneo,))
    if not t:
        raise HTTPException(status_code=404, detail="Torneo no encontrado")
    return t


# ---------------------------------------------------------------- CRUD de torneos
@router.post("/torneos", status_code=201, summary="Crear torneo parametrizado")
def crear_torneo(body: TorneoIn, uid: int = Depends(current_user_id)):
    res = call_proc("sp_crear_torneo", [
        body.nombre, body.deporte, body.modalidad, body.max_participantes,
        body.puntos_victoria, body.puntos_empate, body.criterio_desempate, uid, None])
    return {"id_torneo": res[8], "mensaje": "Torneo creado"}


@router.get("/torneos", summary="Listar torneos (filtro opcional por estado)")
def listar_torneos(estado: Optional[str] = None):
    if estado:
        return fetch_all("SELECT * FROM vw_torneos_resumen WHERE estado=%s ORDER BY id_torneo DESC",
                         (estado.upper(),))
    return fetch_all("SELECT * FROM vw_torneos_resumen ORDER BY id_torneo DESC")


@router.get("/torneos/{id_torneo}", summary="Detalle de un torneo")
def detalle_torneo(id_torneo: int):
    return _torneo_o_404(id_torneo)


@router.put("/torneos/{id_torneo}", summary="Renombrar torneo (solo creador y torneo abierto)")
def renombrar_torneo(id_torneo: int, body: TorneoUpdate, uid: int = Depends(current_user_id)):
    t = fetch_one("SELECT id_creador, estado FROM torneo WHERE id_torneo=%s", (id_torneo,))
    if not t:
        raise HTTPException(404, "Torneo no encontrado")
    if t["id_creador"] != uid:
        raise HTTPException(403, "Solo el creador puede modificar el torneo")
    if t["estado"] != "ABIERTO":
        raise HTTPException(400, "Solo se puede renombrar un torneo abierto")
    execute("UPDATE torneo SET nombre=%s WHERE id_torneo=%s", (body.nombre, id_torneo))
    return {"mensaje": "Torneo actualizado"}


@router.delete("/torneos/{id_torneo}", summary="Eliminar torneo abierto")
def eliminar_torneo(id_torneo: int, uid: int = Depends(current_user_id)):
    call_proc("sp_eliminar_torneo", [id_torneo, uid])
    return {"mensaje": "Torneo eliminado"}


# ---------------------------------------------------------------- Inscripción
@router.post("/torneos/{id_torneo}/unirse", status_code=201, summary="Unirse al torneo")
def unirse(id_torneo: int, body: UnirseIn, uid: int = Depends(current_user_id)):
    res = call_proc("sp_unirse_torneo", [id_torneo, uid, body.nombre_equipo, None])
    return {"id_participante": res[3], "mensaje": "Inscripción exitosa"}


@router.get("/torneos/{id_torneo}/participantes", summary="Participantes del torneo")
def participantes(id_torneo: int):
    _torneo_o_404(id_torneo)
    return fetch_all("SELECT * FROM vw_participantes WHERE id_torneo=%s ORDER BY id_participante",
                     (id_torneo,))


@router.post("/equipos/{id_equipo}/miembros", status_code=201,
             summary="El capitán agrega un integrante a su equipo")
def agregar_miembro(id_equipo: int, body: MiembroIn, uid: int = Depends(current_user_id)):
    eq = fetch_one("""SELECT e.id_torneo, e.id_capitan, t.estado
                        FROM equipo e JOIN torneo t ON t.id_torneo = e.id_torneo
                       WHERE e.id_equipo=%s""", (id_equipo,))
    if not eq:
        raise HTTPException(404, "Equipo no encontrado")
    if eq["id_capitan"] != uid:
        raise HTTPException(403, "Solo el capitán puede agregar miembros")
    if eq["estado"] != "ABIERTO":
        raise HTTPException(400, "El torneo ya no admite cambios")
    u = fetch_one("SELECT id_usuario FROM usuario WHERE email=%s", (body.email.lower(),))
    if not u:
        raise HTTPException(404, "No existe un usuario con ese email")
    dup = fetch_one("""SELECT 1 AS x FROM equipo_miembro m JOIN equipo e ON e.id_equipo = m.id_equipo
                        WHERE e.id_torneo=%s AND m.id_usuario=%s""", (eq["id_torneo"], u["id_usuario"]))
    if dup:
        raise HTTPException(409, "El usuario ya está en un equipo de este torneo")
    execute("INSERT INTO equipo_miembro(id_equipo, id_usuario) VALUES (%s, %s)", (id_equipo, u["id_usuario"]))
    return {"mensaje": "Miembro agregado"}


@router.get("/equipos/{id_equipo}/miembros", summary="Integrantes de un equipo")
def miembros(id_equipo: int):
    return fetch_all("""SELECT u.id_usuario, u.nombre, u.email
                          FROM equipo_miembro m JOIN usuario u ON u.id_usuario = m.id_usuario
                         WHERE m.id_equipo=%s""", (id_equipo,))


# ---------------------------------------------------------------- Competencia
@router.post("/torneos/{id_torneo}/iniciar", summary="Iniciar torneo (sortea y crea el cuadro)")
def iniciar(id_torneo: int, uid: int = Depends(current_user_id)):
    call_proc("sp_iniciar_torneo", [id_torneo, uid])
    return {"mensaje": "Torneo iniciado", "torneo": _torneo_o_404(id_torneo)}


@router.get("/torneos/{id_torneo}/llaves", summary="Cuadro completo agrupado por ronda")
def llaves(id_torneo: int):
    t = _torneo_o_404(id_torneo)
    rows = fetch_all("SELECT * FROM vw_llaves WHERE id_torneo=%s ORDER BY ronda, posicion", (id_torneo,))
    rondas = {}
    for r in rows:
        grupo = rondas.setdefault(r["ronda"], {"numero": r["ronda"], "fase": r["fase"], "enfrentamientos": []})
        grupo["enfrentamientos"].append(r)
    return {"torneo": t, "rondas": list(rondas.values())}


@router.get("/torneos/{id_torneo}/posiciones", summary="Tabla de posiciones")
def posiciones(id_torneo: int):
    _torneo_o_404(id_torneo)
    return fetch_all("""SELECT * FROM vw_posiciones WHERE id_torneo=%s
                         ORDER BY ronda_alcanzada DESC, puntos_acumulados DESC, nombre""", (id_torneo,))


@router.post("/enfrentamientos/{id_enfrentamiento}/resultado",
             summary="Registrar resultado (solo el creador). El ganador avanza automáticamente")
def registrar_resultado(id_enfrentamiento: int, body: ResultadoIn, uid: int = Depends(current_user_id)):
    call_proc("sp_registrar_resultado", [id_enfrentamiento, uid, body.puntos1, body.puntos2])
    partido = fetch_one("SELECT * FROM vw_llaves WHERE id_enfrentamiento=%s", (id_enfrentamiento,))
    return {"mensaje": "Resultado registrado", "enfrentamiento": partido,
            "torneo": _torneo_o_404(partido["id_torneo"])}