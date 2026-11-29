# 🗄️ Banco de dados do R.A.I.L.D.A (Supabase / PostgreSQL)

Esta pasta reúne **todos os scripts SQL** que fazem o sistema funcionar. Juntos, eles criam as 23 tabelas, as funções, o armazenamento de imagens e as permissões — com o mesmo esquema do projeto original.

## ⚡ O jeito rápido (banco novo)

1. Crie um projeto no [Supabase](https://supabase.com).
2. Abra **SQL Editor → New query**.
3. Cole o conteúdo de **[`00_tudo_em_um.sql`](00_tudo_em_um.sql)** e clique em **Run**.
4. Pronto. É seguro rodar de novo: tudo usa `if not exists` / `or replace`.

Depois:

- Em `scripts/script.js`, troque `supabaseUrl` e `supabaseKey` pelos **seus** valores (*Project Settings → API*, chave **anon public**).
- Crie sua conta pelo sistema e torne-se bibliotecário, rodando no SQL Editor (troque o nome de usuário):
  ```sql
  update usuarios_sistema set cargo = 'bibliotecario' where usuario = 'seu_usuario';
  ```

## 📋 Os arquivos, na ordem de execução

| Arquivo | O que faz |
|---|---|
| `00_tudo_em_um.sql` | União de `01` a `07` e `09`, para colar de uma vez. |
| `01_base.sql` | **Núcleo:** `usuarios_sistema`, `acervo`, `exemplar`, `emprestimos`, `reservas`, `favoritos`, `resenhas`, `situacao_exemplar`, `tipo_aquisicao` e as tabelas do chat. |
| `02_chat.sql` | Liga o **tempo real** (Realtime) e as permissões do chat e dos clubes de leitura. |
| `03_feed.sql` | `feed_posts` — feed social, moderação, fotos/GIFs e vários livros por post. |
| `04_desbaste_e_suporte.sql` | `desbastes` (histórico permanente do desbaste) e `suporte_mensagens`. |
| `05_etiquetas.sql` | Marca de "etiqueta já impressa" no acervo. |
| `06_personalizacao_leituras_storage.sql` | `configuracoes_sistema` (white-label) com as **funções protegidas** `salvar_configuracoes` / `restaurar_configuracoes`, `leituras_usuario`, `historico_paginas`, o campo de progresso do feed e os *buckets* `branding` e `capas-leitura`. |
| `07_importacao.sql` | `importacoes` (histórico para apagar o que entrou por importação) e a coluna `origem_id`. |
| `09_notificacoes.sql` | **Notificações:** tabela `notificacoes`, funções `rl_notificar` / `rl_verificar_prazos` e os **gatilhos** que avisam sozinhos (empréstimos, reservas, suporte, resenhas, feed, chat, desbaste, novos usuários e prazos). Sem ele o sino funciona em modo local. |
| `08_legado_opcional.sql` | Tabelas antigas `livros` e `usuarios`. **O sistema atual não usa.** Ignore, a menos que precise manter compatibilidade. |
| `99_corrigir_banco_existente.sql` | **Só para quem já tem um banco** (veja abaixo). |

> Os arquivos `01` a `07` e `09` dependem uns dos outros. Se rodar um por um, **respeite a ordem**.

## 🔧 Já tenho um banco funcionando

Não rode o `00_tudo_em_um.sql` por cima sem necessidade. Faça assim:

1. Rode **`99_corrigir_banco_existente.sql`**. Ele só garante as permissões e colunas que as versões novas do sistema precisam.
2. Rode, em ordem, apenas os arquivos de funções que você ainda **não tem**: `03` a `07` e `09` (notificações).

**Por que o `99` existe:** em alguns bancos, `usuarios_sistema` e `favoritos` tinham permissão só de leitura e inserção. Com o RLS ligado, um `UPDATE` ou `DELETE` sem política **não dá erro — simplesmente não faz nada**. O sistema parece apagar, mas o registro continua lá. O `99` corrige isso.

## 🔐 Segurança — leia antes de usar dados reais

O sistema usa **login próprio** (não o Supabase Auth) e as permissões são **liberadas para o papel `anon`**, que é a chave pública presente no código. Na prática:

- quem tiver a chave do projeto consegue **ler e alterar as tabelas** — incluindo `usuarios_sistema`, onde as senhas ficam em **texto simples**;
- **não use com dados pessoais reais** de outras pessoas enquanto isso não for endurecido, ou mantenha o sistema em rede restrita.

**Exceção que serve de modelo:** `configuracoes_sistema` só é alterada pelas funções `salvar_configuracoes` e `restaurar_configuracoes`, que conferem cargo e senha **no servidor**. Os próximos passos recomendados são: migrar para o **Supabase Auth**, guardar senhas com *hash* e escrever políticas por usuário e por cargo, usando essas funções como exemplo.

## 🧪 Como esta pasta foi conferida

Os scripts foram verificados contra o esquema real do projeto: as **23 tabelas, colunas, tipos e obrigatoriedade** conferem, e a ordem de dependência foi checada (nenhuma tabela é referenciada antes de existir). A execução real depende do seu Supabase; se algum comando apresentar erro, copie a mensagem e abra uma *issue* — todos os arquivos podem ser rodados novamente com segurança.

## 🛠️ Solução de problemas

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| `relation "..." does not exist` | Rodou um arquivo antes do `01_base.sql` | Rode na ordem, ou use o `00_tudo_em_um.sql` |
| Apagar/editar usuário "não faz nada" | Faltam políticas de UPDATE/DELETE | Rode `99_corrigir_banco_existente.sql` |
| Personalização não salva ("funções ausentes") | `06_...sql` não foi executado | Rode o `06_personalizacao_leituras_storage.sql` |
| Upload de logo ou capa falha | *Buckets* não existem | O `06` cria `branding` e `capas-leitura`; confira em *Storage* |
| O sino mostra "Modo local" e não recebe avisos de outros usuários | `09_notificacoes.sql` não foi executado | Rode o `09_notificacoes.sql` |
| Chat não atualiza em tempo real | Realtime não ligado | Rode o `02_chat.sql` |
| Importação do Biblivre rejeita datas | Versão antiga do importador | Use a versão atual: ela grava datas como `AAAA-MM-DD`, que a coluna `date` exige |
