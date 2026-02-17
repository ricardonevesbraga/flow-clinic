# Instalação completa – Flow Clinic (Supabase)

Esta pasta contém **tudo** necessário para subir o backend do Flow Clinic em um projeto Supabase novo:

- **Banco de dados** – scripts SQL (schema + seed opcional)
- **Edge Functions** – funções serverless (criar/atualizar organização, gerenciar usuários)

## Estrutura da pasta

```
install_database/
├── README.md                 (este arquivo)
├── 01_full_schema.sql        (schema completo do banco)
├── 02_seed_optional.sql      (seed opcional)
└── edge_functions/           (Supabase Edge Functions)
    ├── README.md
    ├── create-organization/index.ts
    ├── update-organization/index.ts
    └── manage-organization-users/index.ts
```

## Pré-requisitos

- Conta no [Supabase](https://supabase.com)
- Projeto Supabase criado (o Auth já vem habilitado)

## Como instalar

### Opção 1: Schema completo (recomendado para projeto novo)

1. Acesse o **SQL Editor** do seu projeto no [Dashboard Supabase](https://supabase.com/dashboard).
2. Abra o arquivo **`01_full_schema.sql`** desta pasta.
3. Cole todo o conteúdo no editor e execute (**Run**).
4. (Opcional) Execute **`02_seed_optional.sql`** se quiser dados iniciais (organização demo, planos, etc.).

### Opção 2: Aplicar migrations em ordem

Se preferir aplicar as migrations originais uma a uma (por exemplo, para manter histórico):

1. Execute os arquivos em **`migrations/`** na ordem numérica: `001_...sql`, `002_...sql`, etc.
2. No **009_create_super_admin_seed.sql**, substitua o placeholder pelo UUID do usuário que será super admin (criado antes em Authentication > Users).

## Conteúdo dos scripts (banco)

| Arquivo | Descrição |
|--------|-----------|
| **01_full_schema.sql** | Schema completo: tabelas, funções, RLS, triggers, dados iniciais de planos e global_settings. Equivalente a aplicar todas as migrations em um banco vazio. |
| **02_seed_optional.sql** | Dados opcionais (organização demo). Só faz sentido após criar pelo menos um usuário e, se quiser, um perfil de super admin. |

## Edge Functions

As **Edge Functions** ficam em **`edge_functions/`**:

- **create-organization** – super admin cria nova organização + usuário admin
- **update-organization** – super admin atualiza nome/status da organização
- **manage-organization-users** – super admin adiciona ou remove usuários da organização

Para deploy e uso, veja **`edge_functions/README.md`**. Em resumo: use o Supabase CLI (`supabase functions deploy`) a partir do projeto onde está a pasta `supabase/` (ou copie o conteúdo de `edge_functions/` para `supabase/functions/` e faça o deploy de lá).

## Após a instalação

1. **Super Admin**: Crie um usuário em **Authentication > Users** e depois execute o bloco do migration **009** (em `supabase/migrations/`) com o UUID desse usuário para torná-lo super admin.
2. **Storage**: Crie o bucket **organization-logos** em **Storage** (público) se for usar logo das organizações.
3. **Variáveis de ambiente**: Configure no seu app `VITE_SUPABASE_URL` e `VITE_SUPABASE_PUBLISHABLE_KEY` com os valores do projeto em **Settings > API**.

## Estrutura principal do banco

- **organizations** – Clínicas/consultórios (multi-tenant)
- **profiles** – Perfis de usuário (vinculados a `auth.users` e organização)
- **patients** – Pacientes por organização (com Kanban e observações)
- **appointments** – Compromissos/agenda
- **settings** – Configurações por organização
- **agent_ia_config** – Configuração do agente de IA por organização
- **whatsapp_instances** – Instâncias WhatsApp por organização
- **work_schedules** – Horários de trabalho por usuário/organização
- **subscription_plan_configs** – Definição dos planos (A, B, C, D)
- **global_settings** – Configurações globais (ex.: suporte WhatsApp, API OpenAI)
- **token_usage** – Uso de tokens por organização

RLS (Row Level Security) está habilitado em todas as tabelas; o acesso aos dados é isolado por organização e por super admin.
