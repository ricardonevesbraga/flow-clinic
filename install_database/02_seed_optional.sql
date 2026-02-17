-- =====================================================
-- SEED OPCIONAL - Flow Clinic
-- =====================================================
-- Execute após o 01_full_schema.sql se quiser dados iniciais adicionais.
-- A organização "Clínica Demo" já foi criada pelo schema.
-- Aqui você pode criar settings para a organização demo (opcional).

-- Inserir configurações para a organização Clínica Demo (id fixo do 01_full_schema)
INSERT INTO settings (organization_id, clinic_name, doctor_name, subscription_plan)
SELECT 
  id,
  'FlowClinic',
  'Dr. Silva',
  'premium'
FROM organizations
WHERE slug = 'clinica-demo'
LIMIT 1
ON CONFLICT (organization_id) DO NOTHING;

-- Para criar o primeiro SUPER ADMIN:
-- 1. Crie um usuário em Authentication > Users no Dashboard Supabase.
-- 2. Copie o UUID do usuário.
-- 3. Execute o bloco abaixo substituindo 'COLE-O-UUID-AQUI' pelo UUID:
--
-- INSERT INTO profiles (id, organization_id, full_name, role, is_super_admin, is_active)
-- VALUES (
--   'COLE-O-UUID-AQUI',
--   NULL,
--   'Super Admin',
--   'admin',
--   true,
--   true
-- )
-- ON CONFLICT (id) DO UPDATE SET
--   is_super_admin = true,
--   organization_id = NULL,
--   full_name = EXCLUDED.full_name;
