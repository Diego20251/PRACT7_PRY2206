----------------------------------------------------------------
-- Caso: Clínica MAXSALUD
----------------------------------------------------------------

----------------------------------------------------------------
-- Especificación del Package
----------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_morosidad AS
    v_valor_multa NUMBER;
    v_descuento_multa NUMBER;

    FUNCTION fn_descuento_3ra_edad(p_edad NUMBER) RETURN NUMBER;
    FUNCTION fn_nombre_especialidad(p_esp_id NUMBER) RETURN VARCHAR2;
    PROCEDURE pr_generar_pagos_morosos;
END pkg_morosidad;
/

----------------------------------------------------------------
-- Cuerpo del Package
----------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_morosidad AS

    FUNCTION fn_descuento_3ra_edad(p_edad NUMBER) RETURN NUMBER IS
        v_desc NUMBER := 0;
    BEGIN
        IF p_edad > 70 THEN
            SELECT porcentaje_descto
            INTO v_desc
            FROM porc_descto_3ra_edad
            WHERE p_edad BETWEEN anno_ini AND anno_ter;
        END IF;
        RETURN v_desc;
    END;

    FUNCTION fn_nombre_especialidad(p_esp_id NUMBER) RETURN VARCHAR2 IS
        v_nombre VARCHAR2(25);
    BEGIN
        SELECT nombre
        INTO v_nombre
        FROM especialidad
        WHERE esp_id = p_esp_id;
        RETURN v_nombre;
    END;

    PROCEDURE pr_generar_pagos_morosos IS
        v_anio_anterior NUMBER := TO_NUMBER(TO_CHAR(ADD_MONTHS(SYSDATE,-12),'YYYY'));
    BEGIN
        EXECUTE IMMEDIATE 'TRUNCATE TABLE pago_moroso';

        FOR r IN (
            SELECT pa.ate_id, p.pac_run, p.dv_run,
                   p.pnombre || ' ' || p.apaterno || ' ' || p.amaterno AS nombre_paciente,
                   pa.fecha_venc_pago, pa.fecha_pago,
                   m.esp_id, a.costo, p.fecha_nacimiento
            FROM pago_atencion pa
            JOIN atencion a ON pa.ate_id = a.ate_id
            JOIN paciente p ON a.pac_run = p.pac_run
            JOIN medico m ON a.med_run = m.med_run
            WHERE TO_CHAR(pa.fecha_venc_pago,'YYYY') = v_anio_anterior
              AND pa.fecha_pago > pa.fecha_venc_pago
        ) LOOP
            DECLARE
                v_dias_mora NUMBER;
                v_multa NUMBER;
                v_descuento NUMBER := 0;
                v_obs VARCHAR2(100);
                v_edad NUMBER;
                v_valor_dia NUMBER;
            BEGIN
                v_dias_mora := r.fecha_pago - r.fecha_venc_pago;

                CASE r.esp_id
                    WHEN 1 THEN v_valor_dia := 1200;
                    WHEN 2 THEN v_valor_dia := 1300;
                    WHEN 3 THEN v_valor_dia := 1700;
                    WHEN 4 THEN v_valor_dia := 1700;
                    WHEN 5 THEN v_valor_dia := 1900;
                    WHEN 6 THEN v_valor_dia := 1100;
                    WHEN 7 THEN v_valor_dia := 2000;
                    WHEN 8 THEN v_valor_dia := 2000;
                    WHEN 9 THEN v_valor_dia := 2300;
                    ELSE v_valor_dia := 1000;
                END CASE;

                v_multa := v_dias_mora * v_valor_dia;

                v_edad := TRUNC(MONTHS_BETWEEN(SYSDATE, r.fecha_nacimiento)/12);

                IF v_edad > 70 THEN
                    v_descuento := fn_descuento_3ra_edad(v_edad);
                    v_multa := v_multa - (v_multa * v_descuento/100);
                    v_obs := 'Descuento tercera edad aplicado';
                ELSE
                    v_obs := 'Sin descuento';
                END IF;

                INSERT INTO pago_moroso (
                    pac_run, pac_dv_run, pac_nombre, ate_id,
                    fecha_venc_pago, fecha_pago, dias_morosidad,
                    especialidad_atencion, costo_atencion, monto_multa, observacion
                ) VALUES (
                    r.pac_run, r.dv_run, r.nombre_paciente, r.ate_id,
                    r.fecha_venc_pago, r.fecha_pago, v_dias_mora,
                    fn_nombre_especialidad(r.esp_id),
                    r.costo, v_multa, v_obs
                );
            END;
        END LOOP;
        COMMIT;
    END;

END pkg_morosidad;
/


----------------------------------------------------------------
-- Ejecución y verificación
----------------------------------------------------------------

----------------------------------------------------------------
-- Ejecutar el procedimiento
----------------------------------------------------------------
EXEC pkg_morosidad.pr_generar_pagos_morosos;

----------------------------------------------------------------
-- Verificar resultados
----------------------------------------------------------------
SELECT *
FROM pago_moroso
ORDER BY fecha_venc_pago, pac_nombre;