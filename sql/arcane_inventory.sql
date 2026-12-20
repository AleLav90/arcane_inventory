-- Arcane Inventory Standalone - Tabelle Automatiche (create in automatico anche all'avvio della risorsa!)

CREATE TABLE IF NOT EXISTS `arcane_stashes` (
    `stash_id` VARCHAR(80) NOT NULL,
    `label` VARCHAR(100) NOT NULL DEFAULT 'Contenitore',
    `max_slots` INT NOT NULL DEFAULT 30,
    `max_weight` INT NOT NULL DEFAULT 50000,
    `items` LONGTEXT NOT NULL,
    `owner` VARCHAR(80) DEFAULT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`stash_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `arcane_player_inventories` (
    `identifier` VARCHAR(96) NOT NULL,
    `inventory` LONGTEXT NOT NULL,
    `equipment` LONGTEXT NOT NULL,
    `progression` LONGTEXT DEFAULT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `arcane_ui_layouts` (
    `identifier` VARCHAR(96) NOT NULL,
    `layout_json` LONGTEXT NOT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
