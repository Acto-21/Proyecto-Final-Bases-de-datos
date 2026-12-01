SET NAMES utf8mb4;


DELIMITER $$

-- 1) ¿El cupo es válido? (8, 16 o 32)
CREATE FUNCTION fn_max_valido(p_n INT)
RETURNS BOOLEAN
DETERMINISTIC
BEGIN
    RETURN p_n IN (8, 16, 32);
END$$

-- 2) Número de rondas de un cuadro: log2(n)  -> 8=3, 16=4, 32=5
CREATE FUNCTION fn_total_rondas(p_max INT)
RETURNS INT
DETERMINISTIC
BEGIN
    RETURN ROUND(LOG2(p_max));
END$$

-- 3) Nombre de la fase según cuántos participantes quedan en esa ronda
CREATE FUNCTION fn_nombre_ronda(p_participantes INT)
RETURNS VARCHAR(40)
DETERMINISTIC
BEGIN
    RETURN CASE p_participantes
        WHEN 2  THEN 'Final'
        WHEN 4  THEN 'Semifinal'
        WHEN 8  THEN 'Cuartos de final'
        WHEN 16 THEN 'Octavos de final'
        WHEN 32 THEN 'Dieciseisavos de final'
        ELSE CONCAT('Ronda de ', p_participantes)
    END;
END$$

-- 4) Decide quién avanza: mayor marcador; si hay empate aplica el criterio del torneo
CREATE FUNCTION fn_resolver_ganador(
    p_id_torneo INT, p_id1 INT, p_id2 INT, p_pts1 INT, p_pts2 INT)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_criterio VARCHAR(30);
    DECLARE v_a  INT;
    DECLARE v_b  INT;
    DECLARE v_s1 INT;
    DECLARE v_s2 INT;

    IF p_pts1 > p_pts2 THEN RETURN p_id1; END IF;
    IF p_pts2 > p_pts1 THEN RETURN p_id2; END IF;

    -- Empate: se usa el criterio parametrizado al crear el torneo
    SELECT criterio_desempate INTO v_criterio FROM torneo WHERE id_torneo = p_id_torneo;

    IF v_criterio = 'SORTEO' THEN
        RETURN IF(RAND() < 0.5, p_id1, p_id2);
    END IF;

    IF v_criterio = 'PUNTOS_ACUMULADOS' THEN
        SELECT puntos_acumulados INTO v_a FROM participante WHERE id_participante = p_id1;
        SELECT puntos_acumulados INTO v_b FROM participante WHERE id_participante = p_id2;
        IF v_a > v_b THEN RETURN p_id1; END IF;
        IF v_b > v_a THEN RETURN p_id2; END IF;
    END IF;

    -- Criterio SEMILLA (o empate también en puntos acumulados): menor semilla avanza
    SELECT semilla INTO v_s1 FROM participante WHERE id_participante = p_id1;
    SELECT semilla INTO v_s2 FROM participante WHERE id_participante = p_id2;
    RETURN IF(v_s1 <= v_s2, p_id1, p_id2);
END$$

DELIMITER ;
