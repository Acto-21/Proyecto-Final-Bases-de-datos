SET NAMES utf8mb4;

-- =====================================================
-- 01_schema.sql  ·  Modelo relacional (3FN)
-- =====================================================

CREATE TABLE usuario (
    id_usuario     INT AUTO_INCREMENT PRIMARY KEY,
    nombre         VARCHAR(80)  NOT NULL,
    username       VARCHAR(30)  NOT NULL UNIQUE,
    email          VARCHAR(120) NOT NULL UNIQUE,
    password_hash  VARCHAR(200) NOT NULL,      -- contraseña cifrada: salt$sha256(salt+password)
    fecha_registro DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE deporte (
    id_deporte INT AUTO_INCREMENT PRIMARY KEY,
    nombre     VARCHAR(60) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE torneo (
    id_torneo          INT AUTO_INCREMENT PRIMARY KEY,
    nombre             VARCHAR(100) NOT NULL,
    id_deporte         INT NOT NULL,
    id_creador         INT NOT NULL,
    modalidad          ENUM('INDIVIDUAL','EQUIPO') NOT NULL,
    max_participantes  INT NOT NULL,
    max_integrantes    INT NOT NULL DEFAULT 1,   -- tamaño máximo de cada equipo (1 en individual)
    puntos_victoria    INT NOT NULL DEFAULT 3,
    puntos_empate      INT NOT NULL DEFAULT 1,
    criterio_desempate ENUM('SORTEO','PUNTOS_ACUMULADOS','SEMILLA') NOT NULL DEFAULT 'SORTEO',
    estado             ENUM('ABIERTO','EN_CURSO','FINALIZADO') NOT NULL DEFAULT 'ABIERTO',
    id_campeon         INT NULL,
    fecha_creacion     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT ck_torneo_max    CHECK (max_participantes IN (8,16,32)),
    CONSTRAINT ck_torneo_integ  CHECK (max_integrantes BETWEEN 1 AND 15),
    CONSTRAINT ck_torneo_puntos CHECK (puntos_victoria >= 0 AND puntos_empate >= 0),
    CONSTRAINT fk_torneo_deporte FOREIGN KEY (id_deporte) REFERENCES deporte(id_deporte),
    CONSTRAINT fk_torneo_creador FOREIGN KEY (id_creador) REFERENCES usuario(id_usuario)
) ENGINE=InnoDB;

CREATE TABLE equipo (
    id_equipo  INT AUTO_INCREMENT PRIMARY KEY,
    id_torneo  INT NOT NULL,
    nombre     VARCHAR(80) NOT NULL,
    id_capitan INT NOT NULL,
    CONSTRAINT uq_equipo_torneo UNIQUE (id_torneo, nombre),
    CONSTRAINT fk_equipo_torneo  FOREIGN KEY (id_torneo)  REFERENCES torneo(id_torneo),
    CONSTRAINT fk_equipo_capitan FOREIGN KEY (id_capitan) REFERENCES usuario(id_usuario)
) ENGINE=InnoDB;

CREATE TABLE equipo_miembro (
    id_equipo     INT NOT NULL,
    id_usuario    INT NOT NULL,
    fecha_ingreso DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id_equipo, id_usuario),
    CONSTRAINT fk_miembro_equipo  FOREIGN KEY (id_equipo)  REFERENCES equipo(id_equipo),
    CONSTRAINT fk_miembro_usuario FOREIGN KEY (id_usuario) REFERENCES usuario(id_usuario)
) ENGINE=InnoDB;

-- "participante" unifica al que compite: un usuario (individual) o un equipo.
CREATE TABLE participante (
    id_participante   INT AUTO_INCREMENT PRIMARY KEY,
    id_torneo         INT NOT NULL,
    id_usuario        INT NULL,
    id_equipo         INT NULL,
    semilla           INT NULL,
    puntos_acumulados INT NOT NULL DEFAULT 0,
    estado            ENUM('ACTIVO','ELIMINADO','CAMPEON') NOT NULL DEFAULT 'ACTIVO',
    CONSTRAINT uq_part_usuario UNIQUE (id_torneo, id_usuario),
    CONSTRAINT uq_part_equipo  UNIQUE (id_torneo, id_equipo),
    CONSTRAINT ck_part_tipo CHECK (
        (id_usuario IS NOT NULL AND id_equipo IS NULL) OR
        (id_usuario IS NULL AND id_equipo IS NOT NULL)),
    CONSTRAINT fk_part_torneo  FOREIGN KEY (id_torneo)  REFERENCES torneo(id_torneo),
    CONSTRAINT fk_part_usuario FOREIGN KEY (id_usuario) REFERENCES usuario(id_usuario),
    CONSTRAINT fk_part_equipo  FOREIGN KEY (id_equipo)  REFERENCES equipo(id_equipo)
) ENGINE=InnoDB;

-- El campeón referencia a participante (se agrega después para evitar la dependencia circular)
ALTER TABLE torneo
    ADD CONSTRAINT fk_torneo_campeon FOREIGN KEY (id_campeon) REFERENCES participante(id_participante);

CREATE TABLE ronda (
    id_ronda  INT AUTO_INCREMENT PRIMARY KEY,
    id_torneo INT NOT NULL,
    numero    INT NOT NULL,
    nombre    VARCHAR(40) NOT NULL,
    CONSTRAINT uq_ronda UNIQUE (id_torneo, numero),
    CONSTRAINT fk_ronda_torneo FOREIGN KEY (id_torneo) REFERENCES torneo(id_torneo) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE enfrentamiento (
    id_enfrentamiento INT AUTO_INCREMENT PRIMARY KEY,
    id_ronda          INT NOT NULL,
    posicion          INT NOT NULL,
    id_part1          INT NULL,
    id_part2          INT NULL,
    puntos1           INT NULL,
    puntos2           INT NULL,
    id_ganador        INT NULL,
    estado            ENUM('PENDIENTE','JUGADO') NOT NULL DEFAULT 'PENDIENTE',
    fecha_juego       DATETIME NULL,
    CONSTRAINT uq_enf UNIQUE (id_ronda, posicion),
    CONSTRAINT ck_enf_puntos CHECK (
        (puntos1 IS NULL OR puntos1 >= 0) AND (puntos2 IS NULL OR puntos2 >= 0)),
    CONSTRAINT fk_enf_ronda   FOREIGN KEY (id_ronda)   REFERENCES ronda(id_ronda) ON DELETE CASCADE,
    CONSTRAINT fk_enf_part1   FOREIGN KEY (id_part1)   REFERENCES participante(id_participante),
    CONSTRAINT fk_enf_part2   FOREIGN KEY (id_part2)   REFERENCES participante(id_participante),
    CONSTRAINT fk_enf_ganador FOREIGN KEY (id_ganador) REFERENCES participante(id_participante),
    INDEX idx_enf_estado (estado)
) ENGINE=InnoDB;

CREATE TABLE bitacora_torneo (
    id_bitacora INT AUTO_INCREMENT PRIMARY KEY,
    id_torneo   INT NOT NULL,
    evento      VARCHAR(40)  NOT NULL,
    detalle     VARCHAR(255) NULL,
    fecha       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_bit_torneo FOREIGN KEY (id_torneo) REFERENCES torneo(id_torneo)
) ENGINE=InnoDB;