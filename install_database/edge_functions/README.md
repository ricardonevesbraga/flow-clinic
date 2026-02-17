# Edge Functions – Flow Clinic

Estas são as **Supabase Edge Functions** usadas pelo projeto. Todas exigem que o chamador seja um **super admin** (exceto CORS preflight).

## Funções incluídas

| Função | Descrição | Uso no app |
|--------|-----------|------------|
| **create-organization** | Cria uma nova organização + usuário admin no Auth + perfil + settings | Super admin: cadastro de nova clínica |
| **update-organization** | Atualiza nome e `is_active` de uma organização | Super admin: edição de organização |
| **manage-organization-users** | Cria ou remove usuários de uma organização (action: `create` ou `delete`) | Super admin: adicionar/remover usuários da organização |

## Deploy com Supabase CLI

1. **Instale o Supabase CLI** (se ainda não tiver):
   ```bash
   npm install -g supabase
   ```

2. **Faça login e linke o projeto**:
   ```bash
   supabase login
   supabase link --project-ref SEU_PROJECT_REF
   ```
   O `project-ref` está na URL do projeto no Dashboard (ex.: `detsacgocmirxkgjusdf`).

3. **Copie as funções para o local que o CLI espera**  
   O Supabase CLI procura as funções em `supabase/functions/`. Você pode:
   - Copiar esta pasta `install_database/edge_functions/*` para `supabase/functions/` do seu repositório, **ou**
   - No seu projeto raiz, já existem em `supabase/functions/`; use-as diretamente.

4. **Deploy de todas as funções**:
   ```bash
   supabase functions deploy create-organization
   supabase functions deploy update-organization
   supabase functions deploy manage-organization-users
   ```
   Ou, a partir da raiz do projeto (onde está `supabase/functions/`):
   ```bash
   supabase functions deploy
   ```

5. **Variáveis de ambiente**  
   No Dashboard: **Project Settings > Edge Functions**. As funções usam:
   - `SUPABASE_URL` e `SUPABASE_SERVICE_ROLE_KEY` (já definidos pelo Supabase)
   - `SUPABASE_ANON_KEY` (recomendado para a create-organization validar o token)

   No Dashboard, em **Authentication > Settings**, confira se **“Verify JWT”** está **desativado** para a função `create-organization` se você passar o token no header (a função valida o JWT com a anon key).

## URLs após o deploy

- `https://<SEU_PROJECT_REF>.supabase.co/functions/v1/create-organization`
- `https://<SEU_PROJECT_REF>.supabase.co/functions/v1/update-organization`
- `https://<SEU_PROJECT_REF>.supabase.co/functions/v1/manage-organization-users`

O front-end já usa `VITE_SUPABASE_URL` + `/functions/v1/<nome-da-função>`.

## Uso apenas desta pasta (sem CLI)

Se você quiser **só guardar o código** das Edge Functions aqui (sem fazer deploy por aqui), use esta pasta como referência e faça o deploy a partir do seu repositório principal, onde o `supabase/functions/` já está configurado. Os arquivos desta pasta são cópias das funções do projeto.
