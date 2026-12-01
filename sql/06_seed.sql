SET NAMES utf8mb4;

-- =====================================================
-- 06_seed.sql  ·  Datos de prueba
-- Usuarios: jugador1 ... jugador24  (jugadorN@demo.com)
-- Contraseña de cada uno: Clave<N>#   (ej. jugador1 -> Clave1#)
-- Hash = 's<N>$' + SHA2('s<N>' + 'Clave<N>#')
-- =====================================================

INSERT INTO usuario (nombre, username, email, password_hash)
WITH RECURSIVE n(i) AS (
    SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 24
)
SELECT CONCAT('Jugador ', i),
       CONCAT('jugador', i),
       CONCAT('jugador', i, '@demo.com'),
       CONCAT('s', i, '$', SHA2(CONCAT('s', i, 'Clave', i, '#'), 256))
FROM n;

INSERT INTO deporte (nombre) VALUES
    ('Fútbol'), ('Ajedrez'), ('Tenis de mesa'), ('Baloncesto'), ('Videojuegos');

-- ---------- Procedimientos auxiliares SOLO para sembrar datos (se eliminan al final) ----------
DELIMITER $$

CREATE PROCEDURE sp_seed_inscribir(
    IN p_torneo INT, IN p_desde INT, IN p_hasta INT, IN p_prefijo VARCHAR(40))
BEGIN
    DECLARE v_i   INT;
    DECLARE v_out INT;
    SET v_i = p_desde;
    WHILE v_i <= p_hasta DO
        CALL sp_unirse_torneo(p_torneo, v_i,
             IF(p_prefijo IS NULL, NULL, CONCAT(p_prefijo, ' ', v_i)), v_out);
        SET v_i = v_i + 1;
    END WHILE;
END$$

CREATE PROCEDURE sp_seed_jugar(IN p_torneo INT, IN p_creador INT, IN p_limite INT)
BEGIN
    DECLARE v_id INT;
    DECLARE v_n  INT DEFAULT 0;
    jugar: WHILE v_n < p_limite DO
        SET v_id = (SELECT e.id_enfrentamiento
                      FROM enfrentamiento e JOIN ronda r ON r.id_ronda = e.id_ronda
                     WHERE r.id_torneo = p_torneo AND e.estado = 'PENDIENTE'
                       AND e.id_part1 IS NOT NULL AND e.id_part2 IS NOT NULL
                     ORDER BY r.numero, e.posicion LIMIT 1);
        IF v_id IS NULL THEN LEAVE jugar; END IF;
        CALL sp_registrar_resultado(v_id, p_creador, FLOOR(RAND() * 6), FLOOR(RAND() * 6));
        SET v_n = v_n + 1;
    END WHILE jugar;
END$$

DELIMITER ;

-- sp_crear_torneo(nombre, deporte, modalidad, cupos, max_integrantes, pts_victoria, pts_empate, desempate, creador, OUT id)

-- ---------- Torneo 1: Ajedrez, individual, 8, en curso (2 partidos jugados). Creador: jugador1 ----------
CALL sp_crear_torneo('Copa Relámpago de Ajedrez', 'Ajedrez', 'INDIVIDUAL', 8, 1, 3, 1, 'PUNTOS_ACUMULADOS', 1, @t1);
CALL sp_seed_inscribir(@t1, 1, 8, NULL);
CALL sp_iniciar_torneo(@t1, 1);
CALL sp_seed_jugar(@t1, 1, 2);

-- ---------- Torneo 2: Fútbol, por equipos, 16 equipos de hasta 5, en curso (5 partidos). Creador: jugador2 ----------
CALL sp_crear_torneo('Liga Universitaria de Fútbol', 'Fútbol', 'EQUIPO', 16, 5, 3, 1, 'SORTEO', 2, @t2);
CALL sp_seed_inscribir(@t2, 1, 16, 'Equipo');
-- Los equipos 1..8 reciben un segundo integrante (usuarios 17..24)
INSERT INTO equipo_miembro (id_equipo, id_usuario)
SELECT e.id_equipo, 16 + CAST(SUBSTRING_INDEX(e.nombre, ' ', -1) AS UNSIGNED)
  FROM equipo e
 WHERE e.id_torneo = @t2
   AND CAST(SUBSTRING_INDEX(e.nombre, ' ', -1) AS UNSIGNED) <= 8;
CALL sp_iniciar_torneo(@t2, 2);
CALL sp_seed_jugar(@t2, 2, 5);

-- ---------- Torneo 3: Tenis de mesa, individual, 8, FINALIZADO. Creador: jugador3 ----------
CALL sp_crear_torneo('Open de Tenis de Mesa', 'Tenis de mesa', 'INDIVIDUAL', 8, 1, 2, 1, 'SEMILLA', 3, @t3);
CALL sp_seed_inscribir(@t3, 9, 16, NULL);
CALL sp_iniciar_torneo(@t3, 3);
CALL sp_seed_jugar(@t3, 3, 99);

-- ---------- Torneo 4: Videojuegos, individual, ABIERTO (5 de 8). Creador: jugador1 ----------
CALL sp_crear_torneo('Torneo Relámpago de Videojuegos', 'Videojuegos', 'INDIVIDUAL', 8, 1, 3, 1, 'SORTEO', 1, @t4);
CALL sp_seed_inscribir(@t4, 1, 5, NULL);

-- ---------- Torneo 5: Baloncesto 3x3, por equipos (máx. 3), ABIERTO (3 de 8). Creador: jugador1 ----------
CALL sp_crear_torneo('Copa Basket 3x3', 'Baloncesto', 'EQUIPO', 8, 3, 3, 1, 'PUNTOS_ACUMULADOS', 1, @t5);
CALL sp_seed_inscribir(@t5, 17, 19, 'Basket');
SET @eq := (SELECT id_equipo FROM equipo WHERE id_torneo = @t5 AND nombre = 'Basket 17');
CALL sp_agregar_miembro(@eq, 17, 20);

DROP PROCEDURE sp_seed_inscribir;
DROP PROCEDURE sp_seed_jugar;