-- ============================================================================
-- Proyecto: SIPRE - Sistema Insurtech de Protección por Remesas
-- Archivo: database/functions.sql
-- Descripción: Función transaccional para procesar remesas y emitir pólizas
-- ============================================================================

CREATE OR REPLACE FUNCTION sp_process_remittance_and_emit_policy(
    p_external_ref VARCHAR,
    p_sender_country VARCHAR,
    p_national_id VARCHAR,
    p_full_name VARCHAR,
    p_phone_number VARCHAR,
    p_amount_usd NUMERIC,
    p_rail_provider VARCHAR
)
RETURNS JSONB
LANGUAGE plpgsql
AS $$
DECLARE
    v_beneficiary_id UUID;
    v_remittance_id UUID;
    v_plan RECORD;
    v_policy_id UUID;
    v_policy_number VARCHAR;
    v_end_date TIMESTAMP WITH TIME ZONE;
BEGIN
    -- 1. Idempotencia: Verificar si la remesa ya fue procesada previamente
    IF EXISTS (SELECT 1 FROM remittances WHERE external_reference = p_external_ref) THEN
        RETURN jsonb_build_object(
            'status', 'duplicate',
            'message', 'Esta referencia de remesa ya fue procesada anteriormente.'
        );
    END IF;

    -- 2. Registrar o actualizar al beneficiario (Upsert)
    INSERT INTO beneficiaries (national_id, full_name, phone_number)
    VALUES (p_national_id, p_full_name, p_phone_number)
    ON CONFLICT (national_id) 
    DO UPDATE SET 
        phone_number = EXCLUDED.phone_number,
        full_name = EXCLUDED.full_name
    RETURNING id INTO v_beneficiary_id;

    -- 3. Registrar la remesa entrante
    INSERT INTO remittances (
        external_reference, sender_country, beneficiary_id, amount_usd, rail_provider
    )
    VALUES (
        p_external_ref, p_sender_country, v_beneficiary_id, p_amount_usd, p_rail_provider
    )
    RETURNING id INTO v_remittance_id;

    -- 4. Evaluar el plan de microseguro aplicable según el monto enviado
    SELECT * INTO v_plan
    FROM insurance_plans
    WHERE is_active = TRUE 
      AND min_remittance_usd <= p_amount_usd
    ORDER BY min_remittance_usd DESC
    LIMIT 1;

    -- Si el monto no alcanza el mínimo para cobertura, se registra solo la remesa
    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'status', 'remittance_only',
            'remittance_id', v_remittance_id,
            'message', 'Remesa procesada. Monto inferior al mínimo para activar microseguro.'
        );
    END IF;

    -- 5. Generar número de póliza único y fecha de vencimiento
    v_policy_number := 'SIPRE-' || TO_CHAR(CURRENT_DATE, 'YYYY') || '-' || UPPER(SUBSTRING(REPLACE(uuid_generate_v4()::TEXT, '-', ''), 1, 8));
    v_end_date := CURRENT_TIMESTAMP + (v_plan.duration_days || ' days')::INTERVAL;

    -- 6. Emitir la micropóliza activa
    INSERT INTO micro_policies (
        policy_number, remittance_id, beneficiary_id, plan_id, premium_charged_usd, end_date
    )
    VALUES (
        v_policy_number, v_remittance_id, v_beneficiary_id, v_plan.id, v_plan.premium_usd, v_end_date
    )
    RETURNING id INTO v_policy_id;

    -- 7. Retornar respuesta estructurada para el backend en Delphi/Horse
    RETURN jsonb_build_object(
        'status', 'policy_emitted',
        'remittance_id', v_remittance_id,
        'policy_id', v_policy_id,
        'policy_number', v_policy_number,
        'plan_name', v_plan.name,
        'coverage', v_plan.coverage_details,
        'valid_until', v_end_date
    );
END;
$$;
