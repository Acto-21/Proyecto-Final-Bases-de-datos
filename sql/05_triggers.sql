SET NAMES utf8mb4;

-- =====================================================
-- 05_triggers.sql  ·  Triggers
-- =====================================================
DELIMITER $$

-- ---------------------------------------------------
-- 1) Validar inscripción: cupo, estado y tipo de participante
--    Justificación: protege la regla aunque alguien inserte directo en la BD.
-- ---------------------------------------------------
CREATE TRIGGER trg_participante_bi
BEFORE INSERT ON participante
FOR EACH ROW
BEGIN
    DECLARE v_estado VARCHAR(12);
    DECLARE v_mod    VARCHAR(10);
    DECLARE v_max    INT;
    DECLARE v_n      INT;

    SELECT estado, modalidad, max_participantes INTO v_estado, v_mod, v_max
      FROM torneo WHERE id_torneo = NEW.id_torneo;

    IF v_estado IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El torneo no existe';
    END IF;
    IF v_estado <> 'ABIERTO' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inscripciones cerradas: el torneo ya inició';
    END IF;
    IF v_mod = 'INDIVIDUAL' AND NEW.id_usuario IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Torneo individual: se requiere un usuario';
    END IF;
    IF v_mod = 'EQUIPO' AND NEW.id_equipo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Torneo por equipos: se requiere un equipo';
    END IF;

    SELECT COUNT(*) INTO v_n FROM participante WHERE id_torneo = NEW.id_torneo;
    IF v_n >= v_max THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cupo lleno: no hay más lugares en el torneo';
    END IF;
END$$

-- ---------------------------------------------------
-- 2) Validar cambios en enfrentamientos
--    Justificación: un partido jugado es inmutable (integridad del historial).
-- ---------------------------------------------------
CREATE TRIGGER trg_enfrentamiento_bu
BEFORE UPDATE ON enfrentamiento
FOR EACH ROW
BEGIN
    IF OLD.estado = 'JUGADO' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Un enfrentamiento jugado no se puede modificar';
    END IF;
    IF NEW.id_part1 IS NOT NULL AND NEW.id_part1 = NEW.id_part2 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Un participante no puede enfrentarse a sí mismo';
    END IF;
    IF NEW.estado = 'JUGADO' THEN
        IF NEW.id_part1 IS NULL OR NEW.id_part2 IS NULL OR NEW.id_ganador IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Faltan participantes o ganador para cerrar el partido';
        END IF;
        IF NEW.id_ganador <> NEW.id_part1 AND NEW.id_ganador <> NEW.id_part2 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El ganador debe ser uno de los dos participantes';
        END IF;
    END IF;
END$$

-- ---------------------------------------------------
-- 3) Efectos automáticos al jugarse un partido
--    Justificación: puntos, eliminación y campeón siempre consistentes con el resultado.
--    (No modifica 'enfrentamiento' porque MySQL no lo permite dentro de su propio trigger;
--     el avance a la siguiente ronda lo hace sp_registrar_resultado.)
-- ---------------------------------------------------
CREATE TRIGGER trg_enfrentamiento_au
AFTER UPDATE ON enfrentamiento
FOR EACH ROW
BEGIN
    DECLARE v_id_torneo INT;
    DECLARE v_pv  INT;
    DECLARE v_pe  INT;
    DECLARE v_max INT;
    DECLARE v_numero INT;
    DECLARE v_perdedor INT;

    IF OLD.estado = 'PENDIENTE' AND NEW.estado = 'JUGADO' THEN
        SELECT t.id_torneo, t.puntos_victoria, t.puntos_empate, t.max_participantes, r.numero
          INTO v_id_torneo, v_pv, v_pe, v_max, v_numero
          FROM ronda r JOIN torneo t ON t.id_torneo = r.id_torneo
         WHERE r.id_ronda = NEW.id_ronda;

        SET v_perdedor = IF(NEW.id_ganador = NEW.id_part1, NEW.id_part2, NEW.id_part1);

        IF NEW.puntos1 = NEW.puntos2 THEN
            -- Empate de marcador: ambos reciben puntos de empate
            UPDATE participante SET puntos_acumulados = puntos_acumulados + v_pe
             WHERE id_participante IN (NEW.id_part1, NEW.id_part2);
        ELSE
            UPDATE participante SET puntos_acumulados = puntos_acumulados + v_pv
             WHERE id_participante = NEW.id_ganador;
        END IF;

        UPDATE participante SET estado = 'ELIMINADO' WHERE id_participante = v_perdedor;

        -- Si fue la final: hay campeón y el torneo termina
        IF v_numero = fn_total_rondas(v_max) THEN
            UPDATE participante SET estado = 'CAMPEON' WHERE id_participante = NEW.id_ganador;
            UPDATE torneo SET estado = 'FINALIZADO', id_campeon = NEW.id_ganador
             WHERE id_torneo = v_id_torneo;
        END IF;
    END IF;
END$$

-- ---------------------------------------------------
-- 4) Bitácora de cambios de estado del torneo
--    Justificación: auditoría automática, sin depender de la aplicación.
-- ---------------------------------------------------
CREATE TRIGGER trg_torneo_au_bitacora
AFTER UPDATE ON torneo
FOR EACH ROW
BEGIN
    IF OLD.estado <> NEW.estado THEN
        INSERT INTO bitacora_torneo(id_torneo, evento, detalle)
        VALUES (NEW.id_torneo, NEW.estado,
                CONCAT('Estado: ', OLD.estado, ' -> ', NEW.estado,
                       IF(NEW.id_campeon IS NOT NULL,
                          CONCAT(' | campeón id_participante=', NEW.id_campeon), '')));
    END IF;
END$$

DELIMITER ;