-- =====================================================
-- FLOW CLINIC - Schema completo do banco (Supabase)
-- =====================================================
-- Execute este arquivo no SQL Editor do Supabase em um projeto novo.
-- Cria todas as tabelas, funções, RLS, triggers e dados iniciais.

-- Extensão para UUID (alguns objetos usam uuid_generate_v4)
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ==================== TABELAS ====================

-- 1. Organizações (clínicas/consultórios)
CREATE TABLE IF NOT EXISTS organizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  name TEXT NOT NULL,
  slug TEXT UNIQUE NOT NULL,
  settings JSONB DEFAULT '{}'::jsonb,
  is_active BOOLEAN DEFAULT true,
  logo_url TEXT,
  subscription_plan TEXT DEFAULT 'plano_a' CHECK (subscription_plan IN ('plano_a', 'plano_b', 'plano_c', 'plano_d')),
  plan_features JSONB DEFAULT '{"atendimento_inteligente":false,"agendamento_automatico":false,"lembretes_automaticos":false,"confirmacao_email":false,"base_conhecimento":false,"relatorios_avancados":false,"integracao_whatsapp":false,"multi_usuarios":false,"personalizacao_agente":false,"analytics":false}'::jsonb,
  contact_email TEXT
);
COMMENT ON TABLE organizations IS 'Organizações (clínicas/consultórios) do sistema';
CREATE INDEX IF NOT EXISTS idx_organizations_slug ON organizations(slug);
CREATE INDEX IF NOT EXISTS idx_organizations_subscription_plan ON organizations(subscription_plan);

-- 2. Perfis (vinculados a auth.users)
CREATE TABLE IF NOT EXISTS profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  organization_id UUID REFERENCES organizations(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  full_name TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'doctor' CHECK (role IN ('admin', 'doctor', 'assistant')),
  avatar_url TEXT,
  is_active BOOLEAN DEFAULT true,
  is_super_admin BOOLEAN DEFAULT false,
  CONSTRAINT profiles_super_admin_no_org_check CHECK (
    (is_super_admin = true AND organization_id IS NULL) OR
    (is_super_admin = false AND organization_id IS NOT NULL)
  )
);
COMMENT ON TABLE profiles IS 'Perfis de usuários vinculados às organizações';
CREATE INDEX IF NOT EXISTS idx_profiles_organization_id ON profiles(organization_id);
CREATE INDEX IF NOT EXISTS idx_profiles_super_admin ON profiles(is_super_admin) WHERE is_super_admin = true;

-- 3. Pacientes
CREATE TABLE IF NOT EXISTS patients (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
  name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  phone TEXT NOT NULL,
  status TEXT DEFAULT 'active' CHECK (status IN ('active', 'inactive')),
  last_visit TIMESTAMP WITH TIME ZONE,
  total_visits INTEGER DEFAULT 0,
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  kanban_status TEXT DEFAULT 'novo_contato' CHECK (kanban_status IN ('novo_contato','qualificado','em_atendimento','agendado','aguardando_confirmacao','concluido')),
  observations TEXT,
  resumo TEXT
);
COMMENT ON TABLE patients IS 'Pacientes - acesso isolado por organization_id';
CREATE INDEX IF NOT EXISTS idx_patients_organization_id ON patients(organization_id);
CREATE INDEX IF NOT EXISTS idx_patients_email ON patients(email);
CREATE INDEX IF NOT EXISTS idx_patients_kanban_status ON patients(kanban_status);
CREATE INDEX IF NOT EXISTS idx_patients_org_kanban_status ON patients(organization_id, kanban_status);

-- 4. Compromissos
CREATE TABLE IF NOT EXISTS appointments (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
  date DATE NOT NULL,
  time TEXT NOT NULL,
  patient_id UUID REFERENCES patients(id) ON DELETE CASCADE,
  patient_name TEXT NOT NULL,
  type TEXT NOT NULL,
  status TEXT DEFAULT 'pending' CHECK (status IN ('confirmed', 'pending', 'completed', 'cancelled')),
  observations TEXT,
  start_datetime TEXT,
  end_datetime TEXT,
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  reminder_1_sent BOOLEAN DEFAULT false,
  reminder_2_sent BOOLEAN DEFAULT false,
  reminder_3_sent BOOLEAN DEFAULT false,
  session_id TEXT,
  CONSTRAINT check_start_datetime_format CHECK (start_datetime IS NULL OR start_datetime ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$'),
  CONSTRAINT check_end_datetime_format CHECK (end_datetime IS NULL OR end_datetime ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$')
);
COMMENT ON TABLE appointments IS 'Compromissos - acesso isolado por organization_id';
CREATE INDEX IF NOT EXISTS idx_appointments_organization_id ON appointments(organization_id);
CREATE INDEX IF NOT EXISTS idx_appointments_date ON appointments(date);
CREATE INDEX IF NOT EXISTS idx_appointments_patient_id ON appointments(patient_id);
CREATE INDEX IF NOT EXISTS idx_appointments_start_datetime ON appointments(start_datetime);
CREATE INDEX IF NOT EXISTS idx_appointments_end_datetime ON appointments(end_datetime);
CREATE INDEX IF NOT EXISTS idx_appointments_session_id ON appointments(session_id);
CREATE INDEX IF NOT EXISTS idx_appointments_org_session ON appointments(organization_id, session_id);

-- 5. Configurações (uma por organização)
CREATE TABLE IF NOT EXISTS settings (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
  clinic_name TEXT NOT NULL,
  doctor_name TEXT NOT NULL,
  subscription_plan TEXT DEFAULT 'premium',
  subscription_renews_at TIMESTAMP WITH TIME ZONE,
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  UNIQUE(organization_id)
);
CREATE INDEX IF NOT EXISTS idx_settings_organization_id ON settings(organization_id);

-- 6. Configuração do Agent IA (uma por organização)
CREATE TABLE IF NOT EXISTS agent_ia_config (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
  agent_name TEXT NOT NULL DEFAULT 'Assistente Virtual',
  personality TEXT NOT NULL DEFAULT 'profissional',
  pause_duration_seconds INTEGER NOT NULL DEFAULT 1800 CHECK (pause_duration_seconds >= 60 AND pause_duration_seconds <= 86400),
  customer_pause_duration_seconds INTEGER DEFAULT 300 CHECK (customer_pause_duration_seconds IS NULL OR (customer_pause_duration_seconds >= 60 AND customer_pause_duration_seconds <= 86400)),
  greeting_message TEXT NOT NULL DEFAULT 'Olá! Sou o assistente virtual da clínica. Como posso ajudá-lo hoje?',
  closing_message TEXT NOT NULL DEFAULT 'Foi um prazer atendê-lo! Se precisar de algo mais, estou à disposição.',
  reminder_1_minutes INTEGER DEFAULT 15,
  reminder_2_minutes INTEGER DEFAULT 60,
  reminder_3_minutes INTEGER DEFAULT 1440,
  qualification_questions JSONB DEFAULT '[]'::jsonb,
  confirmation_email_html TEXT,
  openai_api_key TEXT,
  follow_up_1_minutes INTEGER DEFAULT 60,
  follow_up_2_minutes INTEGER DEFAULT 1440,
  follow_up_3_minutes INTEGER DEFAULT 4320,
  UNIQUE(organization_id)
);
COMMENT ON TABLE agent_ia_config IS 'Configurações do Agent IA por organização';
CREATE INDEX IF NOT EXISTS idx_agent_ia_config_organization ON agent_ia_config(organization_id);

-- 7. Instâncias WhatsApp
CREATE TABLE IF NOT EXISTS whatsapp_instances (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
  instance_id TEXT NOT NULL UNIQUE,
  token TEXT NOT NULL,
  instance_name TEXT NOT NULL,
  admin_field_01 TEXT NOT NULL,
  phone TEXT NOT NULL,
  webhook_created TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  qr_code TEXT,
  pairing_code TEXT,
  UNIQUE(organization_id, instance_id)
);
CREATE INDEX IF NOT EXISTS idx_whatsapp_instances_organization ON whatsapp_instances(organization_id);
CREATE INDEX IF NOT EXISTS idx_whatsapp_instances_instance_id ON whatsapp_instances(instance_id);

-- 8. Horários de trabalho (uma linha por usuário por organização)
CREATE TABLE IF NOT EXISTS work_schedules (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  consultation_duration INTEGER DEFAULT 30,
  domingo_is_active BOOLEAN DEFAULT false,
  domingo_inicio_trabalho TEXT,
  domingo_fim_trabalho TEXT,
  domingo_inicio_almoco TEXT,
  domingo_fim_almoco TEXT,
  segunda_is_active BOOLEAN DEFAULT true,
  segunda_inicio_trabalho TEXT DEFAULT '08:00',
  segunda_fim_trabalho TEXT DEFAULT '18:00',
  segunda_inicio_almoco TEXT DEFAULT '12:00',
  segunda_fim_almoco TEXT DEFAULT '13:00',
  terca_is_active BOOLEAN DEFAULT true,
  terca_inicio_trabalho TEXT DEFAULT '08:00',
  terca_fim_trabalho TEXT DEFAULT '18:00',
  terca_inicio_almoco TEXT DEFAULT '12:00',
  terca_fim_almoco TEXT DEFAULT '13:00',
  quarta_is_active BOOLEAN DEFAULT true,
  quarta_inicio_trabalho TEXT DEFAULT '08:00',
  quarta_fim_trabalho TEXT DEFAULT '18:00',
  quarta_inicio_almoco TEXT DEFAULT '12:00',
  quarta_fim_almoco TEXT DEFAULT '13:00',
  quinta_is_active BOOLEAN DEFAULT true,
  quinta_inicio_trabalho TEXT DEFAULT '08:00',
  quinta_fim_trabalho TEXT DEFAULT '18:00',
  quinta_inicio_almoco TEXT DEFAULT '12:00',
  quinta_fim_almoco TEXT DEFAULT '13:00',
  sexta_is_active BOOLEAN DEFAULT true,
  sexta_inicio_trabalho TEXT DEFAULT '08:00',
  sexta_fim_trabalho TEXT DEFAULT '18:00',
  sexta_inicio_almoco TEXT DEFAULT '12:00',
  sexta_fim_almoco TEXT DEFAULT '13:00',
  sabado_is_active BOOLEAN DEFAULT false,
  sabado_inicio_trabalho TEXT,
  sabado_fim_trabalho TEXT,
  sabado_inicio_almoco TEXT,
  sabado_fim_almoco TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(organization_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_work_schedules_org ON work_schedules(organization_id);
CREATE INDEX IF NOT EXISTS idx_work_schedules_user ON work_schedules(user_id);

-- 9. Configuração dos planos de assinatura
CREATE TABLE IF NOT EXISTS subscription_plan_configs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  plan_id TEXT UNIQUE NOT NULL CHECK (plan_id IN ('plano_a', 'plano_b', 'plano_c', 'plano_d')),
  plan_name TEXT NOT NULL,
  plan_description TEXT,
  atendimento_inteligente BOOLEAN DEFAULT false,
  agendamento_automatico BOOLEAN DEFAULT false,
  lembretes_automaticos BOOLEAN DEFAULT false,
  confirmacao_email BOOLEAN DEFAULT false,
  base_conhecimento BOOLEAN DEFAULT false,
  relatorios_avancados BOOLEAN DEFAULT false,
  integracao_whatsapp BOOLEAN DEFAULT false,
  multi_usuarios BOOLEAN DEFAULT false,
  personalizacao_agente BOOLEAN DEFAULT false,
  analytics BOOLEAN DEFAULT false,
  max_agendamentos_mes INTEGER,
  max_mensagens_whatsapp_mes INTEGER,
  max_usuarios INTEGER,
  max_pacientes INTEGER,
  price_monthly DECIMAL(10, 2),
  price_annual DECIMAL(10, 2),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_subscription_plan_configs_plan_id ON subscription_plan_configs(plan_id);

-- 10. Configurações globais
CREATE TABLE IF NOT EXISTS global_settings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  support_whatsapp TEXT,
  openai_api_key TEXT,
  created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);
COMMENT ON TABLE global_settings IS 'Configurações globais do sistema';

-- 11. Uso de tokens por organização
CREATE TABLE IF NOT EXISTS token_usage (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  total_tokens INTEGER NOT NULL DEFAULT 0,
  cost_reais NUMERIC(15, 8) NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now())
);
COMMENT ON TABLE token_usage IS 'Registro de uso de tokens por organização';
CREATE INDEX IF NOT EXISTS idx_token_usage_organization ON token_usage(organization_id);
CREATE INDEX IF NOT EXISTS idx_token_usage_created_at ON token_usage(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_token_usage_org_date ON token_usage(organization_id, created_at DESC);

-- ==================== FUNÇÕES ====================

CREATE OR REPLACE FUNCTION get_user_organization_id()
RETURNS UUID AS $$
  SELECT organization_id FROM profiles WHERE id = auth.uid() LIMIT 1;
$$ LANGUAGE sql SECURITY DEFINER STABLE;

CREATE OR REPLACE FUNCTION is_user_super_admin()
RETURNS BOOLEAN AS $$
  SELECT COALESCE((SELECT is_super_admin FROM profiles WHERE id = auth.uid()), false);
$$ LANGUAGE sql SECURITY DEFINER STABLE;

CREATE OR REPLACE FUNCTION generate_slug(name TEXT)
RETURNS TEXT AS $$
  SELECT lower(regexp_replace(regexp_replace(trim(name), '[^a-zA-Z0-9\s-]', '', 'g'), '\s+', '-', 'g'));
$$ LANGUAGE sql IMMUTABLE;

-- Triggers updated_at
CREATE OR REPLACE FUNCTION update_agent_ia_config_updated_at()
RETURNS TRIGGER AS $$ BEGIN NEW.updated_at = timezone('utc'::text, now()); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION update_whatsapp_instances_updated_at()
RETURNS TRIGGER AS $$ BEGIN NEW.updated_at = timezone('utc'::text, now()); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION update_work_schedules_updated_at()
RETURNS TRIGGER AS $$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION update_subscription_plan_configs_updated_at()
RETURNS TRIGGER AS $$ BEGIN NEW.updated_at = NOW(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION update_global_settings_updated_at()
RETURNS TRIGGER AS $$ BEGIN NEW.updated_at = timezone('utc'::text, now()); RETURN NEW; END;
$$ LANGUAGE plpgsql;

-- ==================== ROW LEVEL SECURITY ====================

ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE patients ENABLE ROW LEVEL SECURITY;
ALTER TABLE appointments ENABLE ROW LEVEL SECURITY;
ALTER TABLE settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE agent_ia_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE whatsapp_instances ENABLE ROW LEVEL SECURITY;
ALTER TABLE work_schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscription_plan_configs ENABLE ROW LEVEL SECURITY;
ALTER TABLE global_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE token_usage ENABLE ROW LEVEL SECURITY;

-- Organizations
CREATE POLICY "Users can view their organization" ON organizations FOR SELECT USING (id = get_user_organization_id());
CREATE POLICY "Admins can update their organization" ON organizations FOR UPDATE USING (
  id = get_user_organization_id() AND EXISTS (SELECT 1 FROM profiles WHERE profiles.id = auth.uid() AND profiles.role = 'admin')
);
CREATE POLICY "Super admins can view all organizations" ON organizations FOR SELECT TO authenticated USING (is_user_super_admin());
CREATE POLICY "Super admins can insert organizations" ON organizations FOR INSERT TO authenticated WITH CHECK (is_user_super_admin());
CREATE POLICY "Super admins can update organizations" ON organizations FOR UPDATE TO authenticated USING (is_user_super_admin());
CREATE POLICY "Super admins can delete organizations" ON organizations FOR DELETE TO authenticated USING (is_user_super_admin());

-- Profiles
CREATE POLICY "Users can view profiles in their organization" ON profiles FOR SELECT USING (organization_id = get_user_organization_id());
CREATE POLICY "Users can view own profile" ON profiles FOR SELECT USING (id = auth.uid());
CREATE POLICY "Users can update own profile" ON profiles FOR UPDATE USING (id = auth.uid());
CREATE POLICY "System can insert profiles" ON profiles FOR INSERT WITH CHECK (true);
CREATE POLICY "Super admins can view all profiles" ON profiles FOR SELECT TO authenticated USING (is_user_super_admin());
CREATE POLICY "Super admins can insert profiles" ON profiles FOR INSERT TO authenticated WITH CHECK (is_user_super_admin());
CREATE POLICY "Super admins can update profiles" ON profiles FOR UPDATE TO authenticated USING (is_user_super_admin());

-- Patients
CREATE POLICY "Users can view patients in their organization" ON patients FOR SELECT USING (organization_id = get_user_organization_id());
CREATE POLICY "Users can insert patients in their organization" ON patients FOR INSERT WITH CHECK (organization_id = get_user_organization_id());
CREATE POLICY "Users can update patients in their organization" ON patients FOR UPDATE USING (organization_id = get_user_organization_id());
CREATE POLICY "Users can delete patients in their organization" ON patients FOR DELETE USING (organization_id = get_user_organization_id());
CREATE POLICY "Super admins can view all patients" ON patients FOR SELECT TO authenticated USING (is_user_super_admin());

-- Appointments
CREATE POLICY "Users can view appointments in their organization" ON appointments FOR SELECT USING (organization_id = get_user_organization_id());
CREATE POLICY "Users can insert appointments in their organization" ON appointments FOR INSERT WITH CHECK (organization_id = get_user_organization_id());
CREATE POLICY "Users can update appointments in their organization" ON appointments FOR UPDATE USING (organization_id = get_user_organization_id());
CREATE POLICY "Users can delete appointments in their organization" ON appointments FOR DELETE USING (organization_id = get_user_organization_id());
CREATE POLICY "Super admins can view all appointments" ON appointments FOR SELECT TO authenticated USING (is_user_super_admin());

-- Settings
CREATE POLICY "Users can view their organization settings" ON settings FOR SELECT USING (organization_id = get_user_organization_id());
CREATE POLICY "Admins can update settings" ON settings FOR UPDATE USING (
  organization_id = get_user_organization_id() AND EXISTS (SELECT 1 FROM profiles WHERE profiles.id = auth.uid() AND profiles.role = 'admin')
);
CREATE POLICY "System can insert settings" ON settings FOR INSERT WITH CHECK (organization_id = get_user_organization_id());
CREATE POLICY "Super admins can view all settings" ON settings FOR SELECT TO authenticated USING (is_user_super_admin());

-- Agent IA Config
CREATE POLICY "Users can view their organization agent config" ON agent_ia_config FOR SELECT USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can create their organization agent config" ON agent_ia_config FOR INSERT WITH CHECK (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can update their organization agent config" ON agent_ia_config FOR UPDATE USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can delete their organization agent config" ON agent_ia_config FOR DELETE USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Super admins have full access to agent config" ON agent_ia_config FOR ALL USING (
  EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_super_admin = true)
);

-- WhatsApp instances
CREATE POLICY "Users can view their organization whatsapp instances" ON whatsapp_instances FOR SELECT USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can create their organization whatsapp instances" ON whatsapp_instances FOR INSERT WITH CHECK (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can update their organization whatsapp instances" ON whatsapp_instances FOR UPDATE USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can delete their organization whatsapp instances" ON whatsapp_instances FOR DELETE USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Super admins have full access to whatsapp instances" ON whatsapp_instances FOR ALL USING (
  EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_super_admin = true)
);

-- Work schedules
CREATE POLICY "Users can view their organization work schedules" ON work_schedules FOR SELECT USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can insert their own work schedules" ON work_schedules FOR INSERT WITH CHECK (
  user_id = auth.uid() AND organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can update their own work schedules" ON work_schedules FOR UPDATE USING (
  user_id = auth.uid() AND organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Users can delete their own work schedules" ON work_schedules FOR DELETE USING (
  user_id = auth.uid() AND organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Super admins have full access to work schedules" ON work_schedules FOR ALL USING (
  EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_super_admin = true)
);

-- Subscription plan configs
CREATE POLICY "Anyone can view plan configs for selection" ON subscription_plan_configs FOR SELECT USING (true);
CREATE POLICY "Super admins can view plan configs" ON subscription_plan_configs FOR SELECT USING (
  EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_super_admin = true)
);
CREATE POLICY "Super admins can manage plan configs" ON subscription_plan_configs FOR ALL USING (
  EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_super_admin = true)
);

-- Global settings
CREATE POLICY "Anyone can read global settings" ON global_settings FOR SELECT USING (true);
CREATE POLICY "Only super admins can update global settings" ON global_settings FOR UPDATE USING (
  EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_super_admin = true)
);

-- Token usage
CREATE POLICY "Users can view their organization tokens" ON token_usage FOR SELECT TO authenticated USING (
  organization_id IN (SELECT organization_id FROM profiles WHERE id = auth.uid())
);
CREATE POLICY "Super admins can view all tokens" ON token_usage FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_super_admin = true)
);
CREATE POLICY "System can insert tokens" ON token_usage FOR INSERT TO authenticated WITH CHECK (true);

-- ==================== TRIGGERS ====================

DROP TRIGGER IF EXISTS update_agent_ia_config_updated_at ON agent_ia_config;
CREATE TRIGGER update_agent_ia_config_updated_at BEFORE UPDATE ON agent_ia_config FOR EACH ROW EXECUTE FUNCTION update_agent_ia_config_updated_at();

DROP TRIGGER IF EXISTS update_whatsapp_instances_updated_at ON whatsapp_instances;
CREATE TRIGGER update_whatsapp_instances_updated_at BEFORE UPDATE ON whatsapp_instances FOR EACH ROW EXECUTE FUNCTION update_whatsapp_instances_updated_at();

DROP TRIGGER IF EXISTS work_schedules_updated_at ON work_schedules;
CREATE TRIGGER work_schedules_updated_at BEFORE UPDATE ON work_schedules FOR EACH ROW EXECUTE FUNCTION update_work_schedules_updated_at();

DROP TRIGGER IF EXISTS subscription_plan_configs_updated_at ON subscription_plan_configs;
CREATE TRIGGER subscription_plan_configs_updated_at BEFORE UPDATE ON subscription_plan_configs FOR EACH ROW EXECUTE FUNCTION update_subscription_plan_configs_updated_at();

DROP TRIGGER IF EXISTS update_global_settings_timestamp ON global_settings;
CREATE TRIGGER update_global_settings_timestamp BEFORE UPDATE ON global_settings FOR EACH ROW EXECUTE FUNCTION update_global_settings_updated_at();

-- ==================== PERMISSÕES ====================

GRANT USAGE ON SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;

-- ==================== DADOS INICIAIS ====================

-- Organização de demonstração
INSERT INTO organizations (id, name, slug, settings)
VALUES (
  '00000000-0000-0000-0000-000000000001',
  'Clínica Demo',
  'clinica-demo',
  '{"theme": "light", "locale": "pt-BR"}'::jsonb
)
ON CONFLICT (slug) DO NOTHING;

-- Registro global de configurações (id fixo para o app referenciar)
INSERT INTO global_settings (id, support_whatsapp, openai_api_key)
VALUES ('00000000-0000-0000-0000-000000000001', NULL, NULL)
ON CONFLICT (id) DO NOTHING;

-- Planos de assinatura (definição 034)
INSERT INTO subscription_plan_configs (
  plan_id, plan_name, plan_description,
  atendimento_inteligente, agendamento_automatico, lembretes_automaticos, confirmacao_email,
  base_conhecimento, relatorios_avancados, integracao_whatsapp, multi_usuarios, personalizacao_agente, analytics,
  max_agendamentos_mes, max_mensagens_whatsapp_mes, max_usuarios, max_pacientes,
  price_monthly, price_annual
) VALUES
  ('plano_a', 'Atendimento', 'Chatbot inteligente com IA para atendimento automatizado via WhatsApp',
   true, false, false, false, false, false, true, false, true, false, NULL, 1000, 1, 500, 97.00, 970.00),
  ('plano_b', 'Atendimento + Conhecimento', 'Atendimento inteligente com base de conhecimento personalizada',
   true, false, false, false, true, false, true, false, true, false, NULL, 2000, 2, 1000, 147.00, 1470.00),
  ('plano_c', 'Atendimento Completo', 'Solução completa: Atendimento IA + Base de Conhecimento + Agendamento Automático',
   true, true, true, true, true, true, true, true, true, true, 2000, 5000, 5, 5000, 297.00, 2970.00),
  ('plano_d', 'Enterprise', 'Plano personalizado para grandes operações - Entre em contato',
   true, true, true, true, true, true, true, true, true, true, NULL, NULL, NULL, NULL, NULL, NULL)
ON CONFLICT (plan_id) DO UPDATE SET
  plan_name = EXCLUDED.plan_name,
  plan_description = EXCLUDED.plan_description,
  atendimento_inteligente = EXCLUDED.atendimento_inteligente,
  agendamento_automatico = EXCLUDED.agendamento_automatico,
  lembretes_automaticos = EXCLUDED.lembretes_automaticos,
  confirmacao_email = EXCLUDED.confirmacao_email,
  base_conhecimento = EXCLUDED.base_conhecimento,
  relatorios_avancados = EXCLUDED.relatorios_avancados,
  integracao_whatsapp = EXCLUDED.integracao_whatsapp,
  multi_usuarios = EXCLUDED.multi_usuarios,
  personalizacao_agente = EXCLUDED.personalizacao_agente,
  analytics = EXCLUDED.analytics,
  max_agendamentos_mes = EXCLUDED.max_agendamentos_mes,
  max_mensagens_whatsapp_mes = EXCLUDED.max_mensagens_whatsapp_mes,
  max_usuarios = EXCLUDED.max_usuarios,
  max_pacientes = EXCLUDED.max_pacientes,
  price_monthly = EXCLUDED.price_monthly,
  price_annual = EXCLUDED.price_annual,
  updated_at = NOW();
