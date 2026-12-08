-- =====================================================================
-- SagipAlert - complete database schema (MySQL 5.7+ / MariaDB 10.3+)
-- Merged from: schema.sql + schema_master_additions.sql + schema_report_additions.sql
--
-- Import this ONE file into an existing, empty database.
-- (In phpMyAdmin: select your database first, then Import.)
-- =====================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- ---------------------------------------------------------------------
-- 0. CLEAN SLATE - drops any leftover tables from earlier failed imports.
--    WARNING: this DELETES existing data in these tables.
--    If you have data you want to keep, export it first or remove this block.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS escalation_alerts;
DROP TABLE IF EXISTS sms_logs;
DROP TABLE IF EXISTS feedback;
DROP TABLE IF EXISTS incident_links;
DROP TABLE IF EXISTS blacklisted_numbers;
DROP TABLE IF EXISTS guest_submission_limits;
DROP TABLE IF EXISTS verified_devices;
DROP TABLE IF EXISTS phone_verifications;
DROP TABLE IF EXISTS retention_settings;
DROP TABLE IF EXISTS agency_resources;
DROP TABLE IF EXISTS agency_coverage;
DROP TABLE IF EXISTS responder_locations;
DROP TABLE IF EXISTS audit_logs;
DROP TABLE IF EXISTS notifications;
DROP TABLE IF EXISTS documents;
DROP TABLE IF EXISTS status_history;
DROP TABLE IF EXISTS response_updates;
DROP TABLE IF EXISTS assignments;
DROP TABLE IF EXISTS incidents;
DROP TABLE IF EXISTS users;
DROP TABLE IF EXISTS agency_categories;
DROP TABLE IF EXISTS agencies;
DROP TABLE IF EXISTS barangays;

-- ---------------------------------------------------------------------
-- 1. Core lookup tables (must exist before users / assignments)
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS barangays (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(80) NOT NULL UNIQUE,
    hall_address VARCHAR(255) NULL,
    latitude DECIMAL(10,7) NULL,
    longitude DECIMAL(10,7) NULL,
    contact_number VARCHAR(30) NULL,
    contact_email VARCHAR(150) NULL,
    authorized_officials TEXT NULL,
    bdrrmc_info TEXT NULL,
    bert_info TEXT NULL,
    health_station TEXT NULL,
    emergency_personnel TEXT NULL,
    emergency_vehicles TEXT NULL,
    rescue_equipment TEXT NULL,
    nearest_police TEXT NULL,
    nearest_fire TEXT NULL,
    nearest_medical TEXT NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS agencies (
    id INT AUTO_INCREMENT PRIMARY KEY,
    official_name VARCHAR(180) NOT NULL,
    category VARCHAR(100) NOT NULL,
    office_address VARCHAR(255) NULL,
    contact_number VARCHAR(30) NULL,
    contact_email VARCHAR(150) NULL,
    latitude DECIMAL(10,7) NULL,
    longitude DECIMAL(10,7) NULL,
    services TEXT NULL,
    supported_incidents TEXT NULL,
    operational_status ENUM('Available','Busy','Responding','Unavailable','Offline') NOT NULL DEFAULT 'Offline',
    verification_status ENUM('Verified','Pending Verification','Unverified','Inactive') NOT NULL DEFAULT 'Pending Verification',
    last_verified_at DATETIME NULL,
    last_verified_by INT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    -- FK on last_verified_by is added at the end of this file (after users exists)
    INDEX idx_agency_category (category),
    INDEX idx_agency_verification (verification_status)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS agency_categories (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. Users
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(120) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE,
    phone VARCHAR(30) NULL,
    password_hash VARCHAR(255) NOT NULL,
    role ENUM('resident','dispatcher','responder','admin') NOT NULL DEFAULT 'resident',
    responder_unit VARCHAR(80) NULL,
    responder_latitude DECIMAL(10,7) NULL,
    responder_longitude DECIMAL(10,7) NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    failed_logins INT NOT NULL DEFAULT 0,
    locked_until DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    agency_id INT NULL,
    barangay_id INT NULL,
    CONSTRAINT fk_users_agency FOREIGN KEY (agency_id) REFERENCES agencies(id) ON DELETE SET NULL,
    CONSTRAINT fk_users_barangay FOREIGN KEY (barangay_id) REFERENCES barangays(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. Incidents (includes is_panic, phone_verified and report indexes)
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS incidents (
    id INT AUTO_INCREMENT PRIMARY KEY,
    reference_no VARCHAR(30) NOT NULL UNIQUE,
    reporter_id INT NULL,
    reporter_name VARCHAR(120) NULL,
    reporter_phone VARCHAR(30) NULL,
    tracking_token VARCHAR(64) NULL UNIQUE,
    incident_type VARCHAR(60) NOT NULL,
    description TEXT NOT NULL,
    barangay VARCHAR(80) NOT NULL,
    address VARCHAR(255) NOT NULL,
    latitude DECIMAL(10,7) NULL,
    longitude DECIMAL(10,7) NULL,
    incident_datetime DATETIME NOT NULL,
    status ENUM('Reported','Verified','Assigned','Responding','Resolved','Archived','Rejected') NOT NULL DEFAULT 'Reported',
    priority ENUM('Low','Medium','High','Critical') NULL,
    severity ENUM('Minor','Moderate','Major','Catastrophic') NULL,
    verified_by INT NULL,
    verified_at DATETIME NULL,
    verification_notes TEXT NULL,
    outcome TEXT NULL,
    resolved_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    is_panic TINYINT(1) NOT NULL DEFAULT 0,
    phone_verified TINYINT(1) NOT NULL DEFAULT 0,
    FOREIGN KEY (reporter_id) REFERENCES users(id),
    FOREIGN KEY (verified_by) REFERENCES users(id),
    INDEX idx_status (status),
    INDEX idx_reporter (reporter_id),
    INDEX idx_incidents_created_at (created_at),
    INDEX idx_incidents_status_created (status, created_at),
    INDEX idx_incidents_barangay_created (barangay, created_at),
    INDEX idx_incidents_type_created (incident_type, created_at),
    INDEX idx_incidents_priority_created (priority, created_at)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. Assignments (includes assigned_at, accepted_at)
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS assignments (
    id INT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NOT NULL,
    responder_id INT NOT NULL,
    assigned_by INT NOT NULL,
    assigned_at DATETIME NULL,
    instructions TEXT NULL,
    agency_id INT NULL,
    responsibility VARCHAR(255) NULL,
    assignment_status ENUM('Pending','Notified','Acknowledged','Accepted','En Route','On Scene','Responding','Operation Ongoing','Completed','Declined','Cancelled') NOT NULL DEFAULT 'Pending',
    priority ENUM('Low','Medium','High','Critical') NOT NULL DEFAULT 'Medium',
    notified_at DATETIME NULL,
    acknowledged_at DATETIME NULL,
    accepted_at DATETIME NULL,
    declined_reason TEXT NULL,
    arrived_at DATETIME NULL,
    cancelled_at DATETIME NULL,
    completed_at DATETIME NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (responder_id) REFERENCES users(id),
    FOREIGN KEY (assigned_by) REFERENCES users(id),
    FOREIGN KEY (agency_id) REFERENCES agencies(id) ON DELETE SET NULL,
    UNIQUE KEY uq_incident_responder (incident_id, responder_id),
    INDEX idx_assignments_incident_status (incident_id, assignment_status, responder_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. Incident-related tables
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS response_updates (
    id INT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NOT NULL,
    user_id INT NOT NULL,
    note TEXT NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES users(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS status_history (
    id INT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NOT NULL,
    old_status VARCHAR(20) NULL,
    new_status VARCHAR(20) NOT NULL,
    changed_by INT NULL,
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (changed_by) REFERENCES users(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS documents (
    id INT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NOT NULL,
    uploaded_by INT NOT NULL,
    doc_type ENUM('Evidence','Official Document') NOT NULL DEFAULT 'Evidence',
    original_name VARCHAR(255) NOT NULL,
    stored_name VARCHAR(100) NOT NULL,
    mime_type VARCHAR(100) NOT NULL,
    size_bytes INT NOT NULL,
    uploaded_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (uploaded_by) REFERENCES users(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notifications (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    incident_id INT NULL,
    message VARCHAR(255) NOT NULL,
    is_read TINYINT(1) NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_user_read (user_id, is_read)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS audit_logs (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NULL,
    action VARCHAR(60) NOT NULL,
    details VARCHAR(500) NULL,
    ip_address VARCHAR(45) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_created (created_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS responder_locations (
    responder_id INT NOT NULL,
    incident_id INT NOT NULL,
    latitude DECIMAL(10,7) NOT NULL,
    longitude DECIMAL(10,7) NOT NULL,
    accuracy_meters DECIMAL(8,2) NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (responder_id, incident_id),
    FOREIGN KEY (responder_id) REFERENCES users(id) ON DELETE CASCADE,
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    INDEX idx_location_updated (updated_at)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. Agency relations
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS agency_coverage (
    id INT AUTO_INCREMENT PRIMARY KEY,
    agency_id INT NOT NULL,
    barangay_id INT NOT NULL,
    coverage_type ENUM('Primary','Secondary','On Request') NOT NULL DEFAULT 'Primary',
    UNIQUE KEY uq_agency_barangay (agency_id, barangay_id),
    FOREIGN KEY (agency_id) REFERENCES agencies(id) ON DELETE CASCADE,
    FOREIGN KEY (barangay_id) REFERENCES barangays(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS agency_resources (
    id INT AUTO_INCREMENT PRIMARY KEY,
    agency_id INT NOT NULL,
    resource_type VARCHAR(80) NOT NULL,
    name VARCHAR(150) NOT NULL,
    identifier VARCHAR(100) NULL,
    status ENUM('Available','Assigned','Responding','Under Maintenance','Unavailable') NOT NULL DEFAULT 'Unavailable',
    assigned_incident_id INT NULL,
    latitude DECIMAL(10,7) NULL,
    longitude DECIMAL(10,7) NULL,
    notes TEXT NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (agency_id) REFERENCES agencies(id) ON DELETE CASCADE,
    FOREIGN KEY (assigned_incident_id) REFERENCES incidents(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. Guest reporting, anti-abuse, SMS, escalation, feedback
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS phone_verifications (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    phone VARCHAR(30) NOT NULL,
    phone_hash CHAR(64) NOT NULL,
    device_id VARCHAR(100) NOT NULL,
    otp_hash CHAR(64) NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    expires_at DATETIME NOT NULL,
    verified_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_phone_device (phone_hash, device_id),
    INDEX idx_expiry (expires_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS verified_devices (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    device_id VARCHAR(100) NOT NULL,
    phone_hash CHAR(64) NOT NULL,
    verified_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    revoked TINYINT(1) NOT NULL DEFAULT 0,
    UNIQUE KEY uq_verified_device (device_id),
    INDEX idx_verified_phone (phone_hash)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS guest_submission_limits (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    identifier_hash CHAR(64) NOT NULL,
    identifier_type ENUM('phone','device','ip') NOT NULL,
    action VARCHAR(40) NOT NULL,
    request_count INT NOT NULL DEFAULT 0,
    window_started_at DATETIME NOT NULL,
    blocked_until DATETIME NULL,
    UNIQUE KEY uq_guest_limit (identifier_hash, identifier_type, action)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS blacklisted_numbers (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    phone VARCHAR(30) NOT NULL,
    phone_hash CHAR(64) NOT NULL UNIQUE,
    reason VARCHAR(255) NOT NULL,
    added_by INT NULL,
    expires_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (added_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS incident_links (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NOT NULL,
    linked_incident_id INT NOT NULL,
    link_status ENUM('possible_duplicate','confirmed','dismissed','merged') NOT NULL DEFAULT 'possible_duplicate',
    distance_meters DECIMAL(10,2) NULL,
    minutes_apart INT NULL,
    confirmed_by INT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_incident_link (incident_id, linked_incident_id),
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (linked_incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (confirmed_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS feedback (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NOT NULL,
    reporter_id INT NULL,
    report_tracking_token VARCHAR(64) NULL,
    rating TINYINT UNSIGNED NOT NULL,
    comment TEXT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_feedback_incident_reporter (incident_id, reporter_id),
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (reporter_id) REFERENCES users(id) ON DELETE SET NULL,
    CONSTRAINT chk_feedback_rating CHECK (rating BETWEEN 1 AND 5)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sms_logs (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NULL,
    phone VARCHAR(30) NOT NULL,
    phone_hash CHAR(64) NOT NULL,
    template VARCHAR(80) NOT NULL,
    language VARCHAR(5) NOT NULL DEFAULT 'en',
    message TEXT NOT NULL,
    provider VARCHAR(40) NOT NULL DEFAULT 'mock',
    status ENUM('queued','sent','delivered','failed') NOT NULL DEFAULT 'queued',
    provider_ref VARCHAR(150) NULL,
    error TEXT NULL,
    attempts INT NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE SET NULL,
    INDEX idx_sms_phone (phone_hash, created_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS escalation_alerts (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    incident_id INT NOT NULL,
    reason ENUM('no_accept','declined','timeout','unattended') NOT NULL,
    raised_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    acknowledged_by INT NULL,
    acknowledged_at DATETIME NULL,
    FOREIGN KEY (incident_id) REFERENCES incidents(id) ON DELETE CASCADE,
    FOREIGN KEY (acknowledged_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_open_alert (acknowledged_at, raised_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS retention_settings (
    id INT AUTO_INCREMENT PRIMARY KEY,
    setting_key VARCHAR(80) NOT NULL UNIQUE,
    setting_value INT NOT NULL,
    description VARCHAR(255) NOT NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT IGNORE INTO retention_settings (setting_key, setting_value, description) VALUES
('phone_mask_days',90,'Days before reporter phone numbers are masked'),
('location_purge_days',30,'Days to retain responder location history'),
('assignment_timeout_minutes',2,'Minutes before an assignment timeout alert'),
('escalation_minutes',5,'Minutes before High/Critical escalation'),
('duplicate_window_minutes',30,'Duplicate detection time window'),
('duplicate_radius_meters',150,'Duplicate detection radius'),
('otp_ttl_minutes',5,'OTP validity in minutes'),
('otp_max_attempts',5,'Maximum OTP attempts'),
('sms_body_purge_days',7,'SMS message body retention');

-- ---------------------------------------------------------------------
-- 8. Circular foreign key (agencies.last_verified_by -> users.id)
--    Added last, once both tables exist.
-- ---------------------------------------------------------------------
ALTER TABLE agencies
    ADD CONSTRAINT fk_agencies_last_verified_by
    FOREIGN KEY (last_verified_by) REFERENCES users(id);

SET FOREIGN_KEY_CHECKS = 1;