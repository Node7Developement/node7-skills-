CREATE TABLE IF NOT EXISTS `node7_skills` (
    `citizenid` VARCHAR(64) NOT NULL,
    `skill_name` VARCHAR(64) NOT NULL,
    `xp` INT UNSIGNED NOT NULL DEFAULT 0,
    `action_count` INT UNSIGNED NOT NULL DEFAULT 0,
    `last_reason` VARCHAR(96) NULL,
    `last_gain` INT NOT NULL DEFAULT 0,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`citizenid`, `skill_name`),
    INDEX `idx_node7_skills_skill` (`skill_name`),
    INDEX `idx_node7_skills_updated` (`updated_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `node7_skill_activity` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `citizenid` VARCHAR(64) NOT NULL,
    `skill_name` VARCHAR(64) NOT NULL,
    `delta` INT NOT NULL,
    `new_xp` INT UNSIGNED NOT NULL DEFAULT 0,
    `reason` VARCHAR(96) NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    INDEX `idx_node7_skill_activity_citizen` (`citizenid`, `id`),
    INDEX `idx_node7_skill_activity_skill` (`skill_name`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
