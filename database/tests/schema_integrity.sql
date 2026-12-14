-- Schema integrity checks. Each block expects a specific outcome; run with psql -v ON_ERROR_STOP=0.
-- Output lines starting PASS/FAIL are collected into docs/project-logbook/testing-record.md.
\set QUIET on
BEGIN;
INSERT INTO users(id,role_id,full_name,email,password_hash) VALUES
 ('00000000-0000-0000-0000-0000000000a1',3,'Admin','admin@x.test','h'),
 ('00000000-0000-0000-0000-0000000000c1',1,'Citizen','cit@x.test','h'),
 ('00000000-0000-0000-0000-0000000000d1',2,'Collector','col@x.test','h');
INSERT INTO wards(id,ward_no,name) VALUES ('00000000-0000-0000-0000-0000000000b1',1,'Ward 1');
INSERT INTO collectors(id,user_id,employee_code) VALUES ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000d1','E1');
INSERT INTO properties(id,property_code,ward_id,owner_name,address,plinth_area_sqm,construction,usage,year_built)
 VALUES ('00000000-0000-0000-0000-0000000000f1','P1','00000000-0000-0000-0000-0000000000b1','O','A',100,'RCC','RESIDENTIAL',2010);
INSERT INTO tax_assessments(id,property_id,financial_year,assessed_on,plinth_area_sqm,age_years,uav,f_struct,f_use,r_tax,
  gross_base_value,depreciation_rate,depreciation,tax_payable,uses_prototype_rates,rate_config_ids)
 VALUES ('00000000-0000-0000-0000-000000000a11','00000000-0000-0000-0000-0000000000f1','2026-27','2026-12-14',100,16,10,1,1,0.1,1000,0.24,240,76,true,'{}');
COMMIT;

DO $$
DECLARE r text;
  PROCEDURE_NAME text;
BEGIN
  -- T1: first completed payment accepted
  INSERT INTO transactions(idempotency_key,assessment_id,property_id,collector_id,channel,amount,status)
   VALUES ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000a11','00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000e1','FIELD_CASH',76,'COMPLETED');
  RAISE NOTICE 'PASS T1 first completed payment accepted';

  -- T2: same idempotency key rejected
  BEGIN
    INSERT INTO transactions(idempotency_key,assessment_id,property_id,collector_id,channel,amount,status)
     VALUES ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000a11','00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000e1','FIELD_CASH',76,'FAILED');
    RAISE NOTICE 'FAIL T2 duplicate idempotency key accepted';
  EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'PASS T2 duplicate idempotency key rejected'; END;

  -- T3: second completed payment, new key, same assessment rejected
  BEGIN
    INSERT INTO transactions(idempotency_key,assessment_id,property_id,collector_id,channel,amount,status)
     VALUES ('22222222-2222-2222-2222-222222222222','00000000-0000-0000-0000-000000000a11','00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000e1','FIELD_CASH',76,'COMPLETED');
    RAISE NOTICE 'FAIL T3 double payment accepted';
  EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'PASS T3 double payment for one assessment rejected'; END;

  -- T4: a FAILED attempt alongside a completed one is allowed
  INSERT INTO transactions(idempotency_key,assessment_id,property_id,payer_user_id,channel,amount,status)
   VALUES ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000a11','00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000c1','UPI_SIM',76,'FAILED');
  RAISE NOTICE 'PASS T4 failed attempt recorded next to completed payment';

  -- T5: payer and collector both set rejected
  BEGIN
    INSERT INTO transactions(idempotency_key,assessment_id,property_id,payer_user_id,collector_id,channel,amount,status)
     VALUES ('44444444-4444-4444-4444-444444444444','00000000-0000-0000-0000-000000000a11','00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000e1','UPI_SIM',76,'FAILED');
    RAISE NOTICE 'FAIL T5 ambiguous actor accepted';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T5 payer+collector both set rejected'; END;

  -- T6: non-positive amount rejected
  BEGIN
    INSERT INTO transactions(idempotency_key,assessment_id,property_id,payer_user_id,channel,amount,status)
     VALUES ('55555555-5555-5555-5555-555555555555','00000000-0000-0000-0000-000000000a11','00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000c1','UPI_SIM',0,'FAILED');
    RAISE NOTICE 'FAIL T6 zero amount accepted';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T6 zero amount rejected'; END;

  -- T7: duplicate email differing only by case rejected
  BEGIN
    INSERT INTO users(role_id,full_name,email,password_hash) VALUES (1,'X','CIT@X.TEST','h');
    RAISE NOTICE 'FAIL T7 case-insensitive duplicate email accepted';
  EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'PASS T7 case-insensitive duplicate email rejected'; END;

  -- T8: non-positive plinth area rejected
  BEGIN
    INSERT INTO properties(property_code,ward_id,owner_name,address,plinth_area_sqm,construction,usage,year_built)
     VALUES ('P2','00000000-0000-0000-0000-0000000000b1','O','A',0,'RCC','RESIDENTIAL',2010);
    RAISE NOTICE 'FAIL T8 zero plinth area accepted';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T8 zero plinth area rejected'; END;

  -- T9: official rate without source reference rejected
  BEGIN
    INSERT INTO tax_rate_configs(financial_year,param_type,param_key,value,is_official,effective_from,created_by)
     VALUES ('2026-27','R_TAX','*',0.1,true,'2026-04-01','00000000-0000-0000-0000-0000000000a1');
    RAISE NOTICE 'FAIL T9 official rate without source accepted';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T9 official rate without source_reference rejected'; END;

  -- T10: two active configs for same parameter rejected
  INSERT INTO tax_rate_configs(financial_year,param_type,param_key,value,effective_from,created_by)
   VALUES ('2026-27','F_USE','COMMERCIAL',2.0,'2026-04-01','00000000-0000-0000-0000-0000000000a1');
  BEGIN
    INSERT INTO tax_rate_configs(financial_year,param_type,param_key,value,effective_from,created_by)
     VALUES ('2026-27','F_USE','COMMERCIAL',3.0,'2026-04-01','00000000-0000-0000-0000-0000000000a1');
    RAISE NOTICE 'FAIL T10 two active configs accepted';
  EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'PASS T10 duplicate active rate config rejected'; END;

  -- T11: two CURRENT assessments for same property+FY rejected
  BEGIN
    INSERT INTO tax_assessments(property_id,financial_year,assessed_on,plinth_area_sqm,age_years,uav,f_struct,f_use,r_tax,
      gross_base_value,depreciation_rate,depreciation,tax_payable,uses_prototype_rates,rate_config_ids)
     VALUES ('00000000-0000-0000-0000-0000000000f1','2026-27','2026-12-14',100,16,10,1,1,0.1,1000,0.24,240,76,true,'{}');
    RAISE NOTICE 'FAIL T11 two current assessments accepted';
  EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'PASS T11 second CURRENT assessment rejected'; END;

  -- T12/T13: audit log chain + append-only
  INSERT INTO audit_logs(action,entity_type,entity_id) VALUES ('A','t','1');
  INSERT INTO audit_logs(action,entity_type,entity_id) VALUES ('B','t','2');
  IF (SELECT a.prev_hash = b.row_hash FROM audit_logs a, audit_logs b WHERE a.action='B' AND b.action='A') THEN
    RAISE NOTICE 'PASS T12 audit hash chain links consecutive rows';
  ELSE RAISE NOTICE 'FAIL T12 audit hash chain broken'; END IF;
  BEGIN UPDATE audit_logs SET action='X'; RAISE NOTICE 'FAIL T13 audit UPDATE allowed';
  EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS T13 audit UPDATE blocked'; END;
  BEGIN DELETE FROM audit_logs; RAISE NOTICE 'FAIL T14 audit DELETE allowed';
  EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS T14 audit DELETE blocked'; END;
  BEGIN TRUNCATE audit_logs; RAISE NOTICE 'FAIL T15 audit TRUNCATE allowed';
  EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS T15 audit TRUNCATE blocked'; END;

  -- T16: signing key must be 32 bytes
  BEGIN
    INSERT INTO signing_keys(key_id,owner_type,public_key) VALUES ('srv-bad','SERVER','\x00');
    RAISE NOTICE 'FAIL T16 short public key accepted';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T16 non-32-byte Ed25519 public key rejected'; END;
END $$;
