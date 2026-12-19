# MeFrita

Protótipo de rede social de humor e autozoeira consentida.

## Frontend atual

- Site estático publicado pelo GitHub Pages.
- Timeline geral com ranking por fogo, comentários e recentes.
- Timeline de pessoas seguidas, perfis, bio e fotos.
- Publicação de fotos e comentários na demonstração local.
- Layout responsivo para desktop e celular.
- Fotos ilustrativas de demonstração servidas pelo Unsplash.
- As fotos que o visitante carrega nesta versão são comprimidas no navegador e ficam no armazenamento local do próprio navegador.

**Limitação importante:** o protótipo ainda não tem autenticação real, banco de dados compartilhado, armazenamento remoto de fotos, moderação operacional ou notificações. Os perfis de demonstração não são contas reais. Não digite senhas verdadeiras nesta versão.

## Preparação do backend Supabase

O arquivo `supabase/schema.sql` prepara a estrutura inicial de dados e políticas de segurança (RLS) para:

- perfis e aceite de termos/maioridade declarada;
- publicações e comentários;
- seguidores/anti-amigos;
- reações de fogo;
- denúncias;
- bucket de imagens com upload restrito à pasta do usuário autenticado.

### Ativação

1. Crie um projeto no Supabase.
2. Abra **SQL Editor** e execute `supabase/schema.sql`.
3. Configure o provedor de e-mail em **Authentication** e os URLs autorizados para o domínio GitHub Pages.
4. Integre o frontend com o Project URL e a chave publicável/anon do Supabase.
5. Nunca coloque a chave `service_role` no frontend ou neste repositório.

O backend não está conectado ao site ainda porque as credenciais de um projeto Supabase não foram fornecidas. GitHub Pages sozinho não executa servidor nem autenticação segura.

## Próximos passos antes de abrir ao público

- Integrar Supabase Auth, Database e Storage ao frontend.
- Criar fluxo de denúncia/moderação e painel administrativo.
- Revisar termos, privacidade, LGPD, direitos de imagem e regras para conteúdo gerado por usuários com assessoria jurídica.
- Adicionar rate limiting, verificação de e-mail, proteção contra spam e política de retenção.
- Definir regras de remoção de conteúdo e canal de contato.
