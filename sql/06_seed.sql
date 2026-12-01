SET NAMES utf8mb4;

-- =====================================================
-- 06_seed.sql  ·  Datos de prueba
-- Usuarios: jugador1@demo.com ... jugador16@demo.com   (password: 123456)
-- =====================================================

-- 16 usuarios (hash = salt$ + SHA2(salt + password))
INSERT INTO usuario (nombre, email, password_hash)
WITH RECURSIVE n(i) AS (
    SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 16
)
SELECT CONCAT('Jugador ', i),
       CONCAT('jugador', i, '@demo.com'),
       CONCAT('s', i, '$', SHA2(CONCAT('s', i, '123456'), 256))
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

-- ---------- Torneo 1: Ajedrez, individual, 8 jugadores, en curso (2 partidos jugados) ----------
CALL sp_crear_torneo('Copa Relámpago de Ajedrez', 'Ajedrez', 'INDIVIDUAL', 8, 3, 1, 'PUNTOS_ACUMULADOS', 1, @t1);
CALL sp_seed_inscribir(@t1, 1, 8, NULL);
CALL sp_iniciar_torneo(@t1, 1);
CALL sp_seed_jugar(@t1, 1, 2);

-- ---------- Torneo 2: Fútbol, por equipos, 16 equipos, en curso (5 partidos jugados) ----------
CALL sp_crear_torneo('Liga Universitaria de Fútbol', 'Fútbol', 'EQUIPO', 16, 3, 1, 'SORTEO', 2, @t2);
CALL sp_seed_inscribir(@t2, 1, 16, 'Equipo');
CALL sp_iniciar_torneo(@t2, 2);
CALL sp_seed_jugar(@t2, 2, 5);

-- ---------- Torneo 3: Tenis de mesa, individual, 8 jugadores, FINALIZADO (con campeón) ----------
CALL sp_crear_torneo('Open de Tenis de Mesa', 'Tenis de mesa', 'INDIVIDUAL', 8, 2, 1, 'SEMILLA', 3, @t3);
CALL sp_seed_inscribir(@t3, 9, 16, NULL);
CALL sp_iniciar_torneo(@t3, 3);
CALL sp_seed_jugar(@t3, 3, 99);

-- ---------- Torneo 4: Videojuegos, individual, ABIERTO (5 de 8 inscritos) ----------
CALL sp_crear_torneo('Torneo Relámpago de Videojuegos', 'Videojuegos', 'INDIVIDUAL', 8, 3, 1, 'SORTEO', 1, @t4);
CALL sp_seed_inscribir(@t4, 1, 5, NULL);

DROP PROCEDURE sp_seed_inscribir;
DROP PROCEDURE sp_seed_jugar;