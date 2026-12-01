SET NAMES utf8mb4;

-- =====================================================
-- 03_procedures.sql  ·  Procedimientos con transacciones
-- =====================================================
DELIMITER $$

-- ---------------------------------------------------
-- 1) Crear torneo (parametrizable por deporte)
-- ---------------------------------------------------
CREATE PROCEDURE sp_crear_torneo(
    IN  p_nombre    VARCHAR(100),
    IN  p_deporte   VARCHAR(60),
    IN  p_modalidad VARCHAR(10),
    IN  p_max       INT,
    IN  p_pv        INT,
    IN  p_pe        INT,
    IN  p_criterio  VARCHAR(20),
    IN  p_id_creador INT,
    OUT p_id_torneo INT)
BEGIN
    DECLARE v_id_deporte INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF fn_max_valido(p_max) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'max_participantes debe ser 8, 16 o 32';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM usuario WHERE id_usuario = p_id_creador) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El usuario creador no existe';
    END IF;

    START TRANSACTION;
        INSERT IGNORE INTO deporte(nombre) VALUES (TRIM(p_deporte));
        SELECT id_deporte INTO v_id_deporte FROM deporte WHERE nombre = TRIM(p_deporte);

        INSERT INTO torneo(nombre, id_deporte, id_creador, modalidad, max_participantes,
                           puntos_victoria, puntos_empate, criterio_desempate)
        VALUES (p_nombre, v_id_deporte, p_id_creador, p_modalidad, p_max, p_pv, p_pe, p_criterio);
        SET p_id_torneo = LAST_INSERT_ID();
    COMMIT;
END$$

-- ---------------------------------------------------
-- 2) Unirse a un torneo (individual o creando un equipo)
-- ---------------------------------------------------
CREATE PROCEDURE sp_unirse_torneo(
    IN  p_id_torneo     INT,
    IN  p_id_usuario    INT,
    IN  p_nombre_equipo VARCHAR(80),
    OUT p_id_participante INT)
BEGIN
    DECLARE v_modalidad VARCHAR(10);
    DECLARE v_estado    VARCHAR(12);
    DECLARE v_id_equipo INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF NOT EXISTS (SELECT 1 FROM usuario WHERE id_usuario = p_id_usuario) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El usuario no existe';
    END IF;

    START TRANSACTION;
        -- Bloquea la fila del torneo: inscripciones simultáneas se serializan
        SELECT modalidad, estado INTO v_modalidad, v_estado
          FROM torneo WHERE id_torneo = p_id_torneo FOR UPDATE;

        IF v_estado IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El torneo no existe';
        END IF;
        IF v_estado <> 'ABIERTO' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El torneo ya no admite inscripciones';
        END IF;

        IF EXISTS (SELECT 1 FROM participante
                    WHERE id_torneo = p_id_torneo AND id_usuario = p_id_usuario)
           OR EXISTS (SELECT 1 FROM equipo_miembro m JOIN equipo e ON e.id_equipo = m.id_equipo
                       WHERE e.id_torneo = p_id_torneo AND m.id_usuario = p_id_usuario) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El usuario ya participa en este torneo';
        END IF;

        IF v_modalidad = 'INDIVIDUAL' THEN
            INSERT INTO participante(id_torneo, id_usuario) VALUES (p_id_torneo, p_id_usuario);
            SET p_id_participante = LAST_INSERT_ID();
        ELSE
            IF p_nombre_equipo IS NULL OR TRIM(p_nombre_equipo) = '' THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Debes indicar nombre_equipo en torneos por equipos';
            END IF;
            INSERT INTO equipo(id_torneo, nombre, id_capitan)
            VALUES (p_id_torneo, TRIM(p_nombre_equipo), p_id_usuario);
            SET v_id_equipo = LAST_INSERT_ID();

            INSERT INTO equipo_miembro(id_equipo, id_usuario) VALUES (v_id_equipo, p_id_usuario);
            INSERT INTO participante(id_torneo, id_equipo) VALUES (p_id_torneo, v_id_equipo);
            SET p_id_participante = LAST_INSERT_ID();
        END IF;
    COMMIT;
END$$

-- ---------------------------------------------------
-- 3) Iniciar torneo: semillas + rondas + cuadro completo
-- ---------------------------------------------------
CREATE PROCEDURE sp_iniciar_torneo(
    IN p_id_torneo INT,
    IN p_id_usuario INT)
BEGIN
    DECLARE v_estado    VARCHAR(12);
    DECLARE v_creador   INT;
    DECLARE v_max       INT;
    DECLARE v_inscritos INT;
    DECLARE v_total     INT;
    DECLARE v_r         INT;
    DECLARE v_pos       INT;
    DECLARE v_partidos  INT;
    DECLARE v_id_ronda  INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT estado, id_creador, max_participantes
          INTO v_estado, v_creador, v_max
          FROM torneo WHERE id_torneo = p_id_torneo FOR UPDATE;

        IF v_estado IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El torneo no existe';
        END IF;
        IF v_creador <> p_id_usuario THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo el creador puede iniciar el torneo';
        END IF;
        IF v_estado <> 'ABIERTO' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El torneo ya fue iniciado';
        END IF;

        SELECT COUNT(*) INTO v_inscritos FROM participante WHERE id_torneo = p_id_torneo;
        IF v_inscritos < v_max THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'El cupo debe estar completo para iniciar el torneo';
        END IF;

        -- Sorteo de semillas 1..N
        UPDATE participante p
        JOIN (SELECT id_participante,
                     ROW_NUMBER() OVER (ORDER BY RAND()) AS rn
                FROM participante WHERE id_torneo = p_id_torneo) s
          ON s.id_participante = p.id_participante
        SET p.semilla = s.rn;

        -- Cuadro completo: rondas y enfrentamientos (vacíos salvo la ronda 1)
        SET v_total = fn_total_rondas(v_max);
        SET v_r = 1;
        WHILE v_r <= v_total DO
            INSERT INTO ronda(id_torneo, numero, nombre)
            VALUES (p_id_torneo, v_r, fn_nombre_ronda(v_max DIV (1 << (v_r - 1))));
            SET v_id_ronda = LAST_INSERT_ID();

            SET v_partidos = v_max DIV (1 << v_r);
            SET v_pos = 1;
            WHILE v_pos <= v_partidos DO
                IF v_r = 1 THEN
                    INSERT INTO enfrentamiento(id_ronda, posicion, id_part1, id_part2)
                    VALUES (v_id_ronda, v_pos,
                        (SELECT id_participante FROM participante
                          WHERE id_torneo = p_id_torneo AND semilla = 2 * v_pos - 1),
                        (SELECT id_participante FROM participante
                          WHERE id_torneo = p_id_torneo AND semilla = 2 * v_pos));
                ELSE
                    INSERT INTO enfrentamiento(id_ronda, posicion) VALUES (v_id_ronda, v_pos);
                END IF;
                SET v_pos = v_pos + 1;
            END WHILE;
            SET v_r = v_r + 1;
        END WHILE;

        UPDATE torneo SET estado = 'EN_CURSO' WHERE id_torneo = p_id_torneo;
    COMMIT;
END$$

-- ---------------------------------------------------
-- 4) Registrar resultado y hacer avanzar al ganador
-- ---------------------------------------------------
CREATE PROCEDURE sp_registrar_resultado(
    IN p_id_enfrentamiento INT,
    IN p_id_usuario INT,
    IN p_pts1 INT,
    IN p_pts2 INT)
BEGIN
    DECLARE v_p1 INT;
    DECLARE v_p2 INT;
    DECLARE v_estado VARCHAR(12);
    DECLARE v_pos INT;
    DECLARE v_numero INT;
    DECLARE v_id_torneo INT;
    DECLARE v_creador INT;
    DECLARE v_max INT;
    DECLARE v_estado_torneo VARCHAR(12);
    DECLARE v_ganador INT;
    DECLARE v_sig_ronda INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_pts1 < 0 OR p_pts2 < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Los puntos no pueden ser negativos';
    END IF;

    START TRANSACTION;
        SELECT e.id_part1, e.id_part2, e.estado, e.posicion, r.numero,
               t.id_torneo, t.id_creador, t.max_participantes, t.estado
          INTO v_p1, v_p2, v_estado, v_pos, v_numero,
               v_id_torneo, v_creador, v_max, v_estado_torneo
          FROM enfrentamiento e
          JOIN ronda  r ON r.id_ronda  = e.id_ronda
          JOIN torneo t ON t.id_torneo = r.id_torneo
         WHERE e.id_enfrentamiento = p_id_enfrentamiento
           FOR UPDATE;

        IF v_estado IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El enfrentamiento no existe';
        END IF;
        IF v_creador <> p_id_usuario THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo el creador puede registrar resultados';
        END IF;
        IF v_estado_torneo <> 'EN_CURSO' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El torneo no está en curso';
        END IF;
        IF v_estado = 'JUGADO' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Este enfrentamiento ya fue jugado';
        END IF;
        IF v_p1 IS NULL OR v_p2 IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aún no están definidos ambos participantes';
        END IF;

        SET v_ganador = fn_resolver_ganador(v_id_torneo, v_p1, v_p2, p_pts1, p_pts2);

        -- El trigger trg_enfrentamiento_au suma puntos, elimina al perdedor y cierra el torneo
        UPDATE enfrentamiento
           SET puntos1 = p_pts1, puntos2 = p_pts2, id_ganador = v_ganador,
               estado = 'JUGADO', fecha_juego = NOW()
         WHERE id_enfrentamiento = p_id_enfrentamiento;

        -- Avance al cuadro siguiente: posición p -> ceil(p/2); impar = lado 1, par = lado 2
        IF v_numero < fn_total_rondas(v_max) THEN
            SELECT id_ronda INTO v_sig_ronda FROM ronda
             WHERE id_torneo = v_id_torneo AND numero = v_numero + 1;

            IF MOD(v_pos, 2) = 1 THEN
                UPDATE enfrentamiento SET id_part1 = v_ganador
                 WHERE id_ronda = v_sig_ronda AND posicion = (v_pos + 1) DIV 2;
            ELSE
                UPDATE enfrentamiento SET id_part2 = v_ganador
                 WHERE id_ronda = v_sig_ronda AND posicion = (v_pos + 1) DIV 2;
            END IF;
        END IF;
    COMMIT;
END$$

-- ---------------------------------------------------
-- 5) Eliminar un torneo abierto (borrado ordenado)
-- ---------------------------------------------------
CREATE PROCEDURE sp_eliminar_torneo(
    IN p_id_torneo INT,
    IN p_id_usuario INT)
BEGIN
    DECLARE v_estado  VARCHAR(12);
    DECLARE v_creador INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT estado, id_creador INTO v_estado, v_creador
          FROM torneo WHERE id_torneo = p_id_torneo FOR UPDATE;

        IF v_estado IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El torneo no existe';
        END IF;
        IF v_creador <> p_id_usuario THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo el creador puede eliminar el torneo';
        END IF;
        IF v_estado <> 'ABIERTO' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden eliminar torneos abiertos';
        END IF;

        DELETE m FROM equipo_miembro m JOIN equipo e ON e.id_equipo = m.id_equipo
         WHERE e.id_torneo = p_id_torneo;
        DELETE FROM participante     WHERE id_torneo = p_id_torneo;
        DELETE FROM equipo           WHERE id_torneo = p_id_torneo;
        DELETE FROM bitacora_torneo  WHERE id_torneo = p_id_torneo;
        DELETE FROM torneo           WHERE id_torneo = p_id_torneo;
    COMMIT;
END$$

DELIMITER ;