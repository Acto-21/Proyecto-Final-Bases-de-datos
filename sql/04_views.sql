SET NAMES utf8mb4;

-- =====================================================
-- 04_views.sql  ·  Vistas
-- =====================================================

-- Nombre de cada participante (usuario o equipo). Evita guardar nombres duplicados (3FN)
CREATE OR REPLACE VIEW vw_participantes AS
SELECT p.id_participante,
       p.id_torneo,
       p.id_usuario,
       p.id_equipo,
       COALESCE(u.nombre, e.nombre)                     AS nombre,
       IF(p.id_usuario IS NULL, 'EQUIPO', 'INDIVIDUAL') AS tipo,
       p.semilla,
       p.puntos_acumulados,
       p.estado
FROM participante p
LEFT JOIN usuario u ON u.id_usuario = p.id_usuario
LEFT JOIN equipo  e ON e.id_equipo  = p.id_equipo;

-- Qué usuarios pertenecen a cada participante (individual = él mismo; equipo = sus integrantes)
CREATE OR REPLACE VIEW vw_usuario_participante AS
SELECT p.id_participante, p.id_torneo, p.id_usuario
  FROM participante p
 WHERE p.id_usuario IS NOT NULL
UNION ALL
SELECT p.id_participante, p.id_torneo, m.id_usuario
  FROM participante p
  JOIN equipo_miembro m ON m.id_equipo = p.id_equipo;

-- Resumen de torneos: JOIN de torneo + deporte + usuario + campeón, con la ronda actual
CREATE OR REPLACE VIEW vw_torneos_resumen AS
SELECT t.id_torneo,
       t.nombre,
       d.nombre AS deporte,
       t.modalidad,
       t.max_participantes,
       t.max_integrantes,
       (SELECT COUNT(*) FROM participante p WHERE p.id_torneo = t.id_torneo) AS inscritos,
       t.puntos_victoria,
       t.puntos_empate,
       t.criterio_desempate,
       t.estado,
       CASE t.estado
            WHEN 'ABIERTO'    THEN 'Inscripciones abiertas'
            WHEN 'FINALIZADO' THEN 'Finalizado'
            ELSE (SELECT r.nombre
                    FROM ronda r JOIN enfrentamiento e ON e.id_ronda = r.id_ronda
                   WHERE r.id_torneo = t.id_torneo AND e.estado = 'PENDIENTE'
                   ORDER BY r.numero LIMIT 1)
       END AS ronda_actual,
       t.id_creador,
       u.nombre AS creador,
       c.nombre AS campeon,
       t.fecha_creacion
FROM torneo t
JOIN deporte d ON d.id_deporte = t.id_deporte
JOIN usuario u ON u.id_usuario = t.id_creador
LEFT JOIN vw_participantes c ON c.id_participante = t.id_campeon;

-- Llaves / cuadro del torneo: JOIN de enfrentamiento + ronda + participantes
CREATE OR REPLACE VIEW vw_llaves AS
SELECT r.id_torneo,
       r.numero  AS ronda,
       r.nombre  AS fase,
       e.id_enfrentamiento,
       e.posicion,
       e.id_part1,
       a.nombre  AS participante1,
       e.puntos1,
       e.id_part2,
       b.nombre  AS participante2,
       e.puntos2,
       e.id_ganador,
       g.nombre  AS ganador,
       e.estado
FROM enfrentamiento e
JOIN ronda r ON r.id_ronda = e.id_ronda
LEFT JOIN vw_participantes a ON a.id_participante = e.id_part1
LEFT JOIN vw_participantes b ON b.id_participante = e.id_part2
LEFT JOIN vw_participantes g ON g.id_participante = e.id_ganador;

-- Tabla de posiciones
CREATE OR REPLACE VIEW vw_posiciones AS
SELECT p.id_torneo,
       p.id_participante,
       p.nombre,
       p.tipo,
       p.puntos_acumulados,
       p.estado,
       (SELECT COUNT(*) FROM enfrentamiento e
         WHERE e.id_ganador = p.id_participante)                     AS victorias,
       (SELECT COUNT(*) FROM enfrentamiento e
         WHERE e.estado = 'JUGADO'
           AND p.id_participante IN (e.id_part1, e.id_part2)
           AND e.id_ganador <> p.id_participante)                    AS derrotas,
       (SELECT COALESCE(MAX(r.numero), 0)
          FROM enfrentamiento e JOIN ronda r ON r.id_ronda = e.id_ronda
         WHERE p.id_participante IN (e.id_part1, e.id_part2))        AS ronda_alcanzada
FROM vw_participantes p;

-- Equipos con su capitán y cantidad de integrantes
CREATE OR REPLACE VIEW vw_equipos AS
SELECT e.id_equipo,
       e.id_torneo,
       e.nombre,
       e.id_capitan,
       u.nombre AS capitan,
       t.max_integrantes,
       (SELECT COUNT(*) FROM equipo_miembro m WHERE m.id_equipo = e.id_equipo) AS integrantes
FROM equipo e
JOIN usuario u ON u.id_usuario = e.id_capitan
JOIN torneo  t ON t.id_torneo  = e.id_torneo;

-- Bitácora de auditoría (alimentada por trg_torneo_au_bitacora)
CREATE OR REPLACE VIEW vw_bitacora AS
SELECT b.id_bitacora,
       b.id_torneo,
       t.nombre AS torneo,
       b.evento,
       b.detalle,
       b.fecha
FROM bitacora_torneo b
JOIN torneo t ON t.id_torneo = b.id_torneo;