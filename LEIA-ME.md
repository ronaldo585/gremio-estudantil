# Grêmio Estudantil

Agenda, atas e prestação de contas do grêmio. As páginas ficam no GitHub Pages; as contas e o banco ficam no Supabase.

## 1. Preparar o Supabase

1. Em https://supabase.com/dashboard, crie um projeto novo só para o grêmio.
2. Abra **SQL Editor**, cole todo o conteúdo de `supabase.sql` e clique em **Run**.
3. Em **Authentication > Sign In / Providers > Email**, desligue **Confirm email**, ponha **12** no tamanho mínimo da senha e salve. O Supabase gratuito só envia e-mail para a equipe do projeto; por isso quem confere os cadastros é o administrador do grêmio.
4. Clique em **Connect** (ou abra **Settings > API Keys**) e copie o endereço do projeto e a chave **publishable**.
5. Abra `config.js` e cole os dois. Eles podem ficar públicos. **Nunca use a chave `secret` ou `service_role`.**

## 2. Criar a conta do administrador

Abra `login.html` no seu computador e cadastre-se **antes de publicar o site**. A primeira conta criada vira a administradora.

## 3. Publicar no GitHub Pages

1. No GitHub, crie um repositório **público**.
2. Em **Add file > Upload files**, envie todos os arquivos desta pasta e confirme.
3. Em **Settings > Pages**, escolha **Deploy from a branch**, branch `main`, pasta `/ (root)`, e salve.
4. Em alguns minutos o endereço aparece nessa mesma tela, no formato `https://SEU-USUARIO.github.io/NOME-DO-REPOSITORIO/`.

Não envie a pasta antiga do projeto nem arquivos de cópia (`gremio-AAAA-MM-DD.json`): o repositório é público.

## Trazer os registros da versão antiga

Na versão antiga, clique em **Exportar dados**. Na nova, entre e use **Importar cópia**. As contas não são levadas; cada pessoa se cadastra de novo.

## No dia a dia

- **Cadastro:** a pessoa se cadastra e o administrador libera em **Membros**.
- **Esqueci minha senha:** o administrador clica em **Gerar código de senha** e entrega o código. Vale 24 horas e uma única vez.
- **Tenha dois administradores.** Se o único administrador perder a senha, torne outro membro administrador no **SQL Editor** (troque o e-mail):
  `update gremio.members set role='admin', status='active' where email='pessoa@exemplo.com';`
- **Pausa por falta de uso:** no plano gratuito, o Supabase pausa o projeto depois de cerca de 7 dias com pouco uso, como nas férias. Os dados continuam lá: abra o painel do Supabase e clique em **Resume project**.
- **Faça cópias:** clique em **Exportar dados** de vez em quando e guarde o arquivo.
- Todo membro liberado vê e altera a agenda, as atas e o caixa de todas as diretorias.

## Arquivos

- `config.js`: endereço e chave pública do Supabase.
- `supabase.sql`: tabelas, regras e funções do banco.
- `nuvem.js`: ligação com o Supabase. `supabase.js`: biblioteca oficial.
- `auth.js`: entrar, cadastrar, recuperar senha e Minha conta. `membros.js`: tela do administrador.
- `index.html`, `diretorias.js`, `style.css`, `diretorias.css`: painel.
