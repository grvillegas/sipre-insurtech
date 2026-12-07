-- ============================================================================
-- Proyecto: SIPRE - Sistema Insurtech de Protección por Remesas
-- Archivo: database/init.sql
-- Motor: PostgreSQL 14+
-- Autor: Ing. Gustavo Rodríguez
-- ============================================================================

-- Habilitar extensión para generación de UUIDs únicos
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. Tabla de Beneficiarios (Receptores en Venezuela)
CREATE TABLE beneficiaries (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    national_id VARCHAR(20) UNIQUE NOT NULL, -- Cédula de identidad (Ej: V-12345678)
    full_name VARCHAR(150) NOT NULL,
    phone_number VARCHAR(20) NOT NULL,       -- Clave para notificaciones SMS/WhatsApp y Pago Móvil
    email VARCHAR(120),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 2. Tabla de Productos / Reglas de Microseguros
CREATE TABLE insurance_plans (
    id SERIAL PRIMARY KEY,
    code VARCHAR(30) UNIQUE NOT NULL,        -- Ej: 'MED-BASIC-30'
    name VARCHAR(100) NOT NULL,              -- Ej: 'Asistencia Médica Primaria 30 Días'
    min_remittance_usd NUMERIC(10, 2) NOT NULL, -- Monto mínimo de remesa para activar este plan
    premium_usd NUMERIC(10, 2) NOT NULL,        -- Costo de la micro-prima (Ej: 1.50 USD)
    duration_days INT NOT NULL DEFAULT 30,
    coverage_details JSONB NOT NULL,         -- Reglas dinámicas (consultas, telemedicina, emergencias)
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 3. Tabla de Remesas (Evento Disparador recibido vía Webhook)
CREATE TABLE remittances (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    external_reference VARCHAR(100) UNIQUE NOT NULL, -- ID de transacción de la remesadora/exchange
    sender_country VARCHAR(50) NOT NULL,
    beneficiary_id UUID NOT NULL REFERENCES beneficiaries(id),
    amount_usd NUMERIC(12, 2) NOT NULL,
    rail_provider VARCHAR(50) NOT NULL,              -- Ej: 'USDT_TRON', 'ZELLE_BRIDGE', 'REMESA_LOCAL'
    status VARCHAR(20) NOT NULL DEFAULT 'COMPLETED',
    processed_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 4. Tabla de Micropólizas Emitidas
CREATE TABLE micro_policies (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    policy_number VARCHAR(40) UNIQUE NOT NULL,       -- Ej: 'SIPRE-2026-00001'
    remittance_id UUID UNIQUE NOT NULL REFERENCES remittances(id),
    beneficiary_id UUID NOT NULL REFERENCES beneficiaries(id),
    plan_id INT NOT NULL REFERENCES insurance_plans(id),
    premium_charged_usd NUMERIC(10, 2) NOT NULL,
    start_date TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    end_date TIMESTAMP WITH TIME ZONE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',    -- 'ACTIVE', 'EXPIRED', 'CLAIMED'
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Índices para optimizar consultas desde la API (Delphi + Horse) y App Móvil (Flutter)
CREATE INDEX idx_beneficiaries_national_id ON beneficiaries(national_id);
CREATE INDEX idx_remittances_beneficiary ON remittances(beneficiary_id);
CREATE INDEX idx_policies_beneficiary_status ON micro_policies(beneficiary_id, status);
CREATE INDEX idx_policies_end_date ON micro_policies(end_date);

-- ============================================================================
-- Datos Semilla (Seed Data) para pruebas iniciales del MVP
-- ============================================================================
INSERT INTO insurance_plans (code, name, min_remittance_usd, premium_usd, duration_days, coverage_details)
VALUES 
(
    'SIPRE-MED-30',
    'Protección Médica Familiar 30 Días',
    20.00,
    1.50,
    30,
    '{
        "telemedicina_24_7": true,
        "atencion_primaria_domicilio": 2,
        "emergencias_accidentes_usd": 500,
        "descuento_farmacias_pct": 15
    }'::jsonb
),
(
    'SIPRE-PLUS-30',
    'Protección Integral Plus 30 Días',
    100.00,
    3.00,
    30,
    '{
        "telemedicina_24_7": true,
        "atencion_primaria_domicilio": 4,
        "emergencias_accidentes_usd": 1500,
        "asistencia_funeraria_usd": 1000,
        "laboratorio_basico": true
    }'::jsonb
);
