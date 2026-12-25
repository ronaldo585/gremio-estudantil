-- Banco do Grêmio Estudantil. Cole tudo no SQL Editor do Supabase e clique em Run.
-- Pode ser executado de novo sem apagar contas nem registros.
--
-- As tabelas ficam no esquema "gremio", que o site não alcança diretamente.
-- O site só usa as funções "gremio_..." abaixo, e cada uma confere quem está pedindo.

begin;

create extension if not exists pgcrypto with schema extensions;
create schema if not exists gremio;
revoke all on schema gremio from public, anon, authenticated;

create table if not exists gremio.members (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  email text not null,
  director text not null,
  status text not null default 'pending' check (status in ('pending','active','blocked')),
  role text not null default 'member' check (role in ('member','admin')),
  reset_hash text,
  reset_expires_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists gremio.shared_data (
  id text primary key,
  data jsonb not null default '{"events":[],"minutes":[],"cash":[]}',
  revision integer not null default 0
);
insert into gremio.shared_data (id) values ('gremio') on conflict do nothing;
alter table gremio.members enable row level security;
alter table gremio.shared_data enable row level security;
revoke all on all tables in schema gremio from public, anon, authenticated;

create or replace function gremio.is_director(value text) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(value in ('Presidente','Vice-Presidente','Secretaria','Pres. Líderes de Turma','Diretor de Cultura','Dir. Saúde e Meio Amb.','Diretor de Esportes','Diretora Social','Tesoureiros','Diretor de Imprensa','Dir. Políticas Educacionais'), false)
$$;

-- Cada cadastro feito pelo site vira um membro. O primeiro é o administrador; os outros aguardam liberação.
create or replace function gremio.on_signup() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(new.raw_user_meta_data->>'name',''));
  v_director text := new.raw_user_meta_data->>'director';
  v_first boolean;
begin
  if coalesce(new.raw_user_meta_data->>'app','') <> 'gremio' then return new; end if;
  if char_length(v_name) not between 2 and 100 or not gremio.is_director(v_director) then
    raise exception 'Cadastro inválido.';
  end if;
  perform pg_advisory_xact_lock(hashtext('gremio.primeiro_membro'));
  v_first := not exists (select 1 from gremio.members);
  insert into gremio.members (id,name,email,director,status,role)
  values (new.id, v_name, new.email, v_director,
          case when v_first then 'active' else 'pending' end,
          case when v_first then 'admin' else 'member' end);
  return new;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'gremio_on_signup' and tgrelid = 'auth.users'::regclass) then
    create trigger gremio_on_signup after insert on auth.users for each row execute function gremio.on_signup();
  end if;
end $$;

-- Confere a conta e se a sessão ainda existe (trocar a senha encerra as sessões abertas).
create or replace function gremio.session_user_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select s.user_id from auth.sessions s
  where s.id::text = auth.jwt()->>'session_id' and s.user_id = auth.uid()
$$;
create or replace function gremio.require_member(need_admin boolean default false) returns gremio.members
language plpgsql stable security definer set search_path = '' as $$
declare m gremio.members;
begin
  select * into m from gremio.members where id = gremio.session_user_id() and status = 'active';
  if not found then raise exception 'Entre na sua conta para continuar.' using errcode = 'PT401'; end if;
  if need_admin and m.role <> 'admin' then
    raise exception 'Somente administradores podem gerenciar membros.' using errcode = 'PT403';
  end if;
  return m;
end $$;

create or replace function gremio.ok_text(v jsonb, max integer) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(jsonb_typeof(v) = 'string' and btrim(v #>> '{}', E' \t\r\n') <> '' and char_length(v #>> '{}') <= max, false)
$$;
create or replace function gremio.ok_date(v jsonb) returns boolean
language plpgsql immutable set search_path = '' as $$
begin
  if jsonb_typeof(v) is distinct from 'string' or (v #>> '{}') !~ '^\d{4}-\d{2}-\d{2}$' then return false; end if;
  perform make_date(substr(v #>> '{}',1,4)::int, substr(v #>> '{}',6,2)::int, substr(v #>> '{}',9,2)::int);
  return true;
exception when others then return false;
end $$;
create or replace function gremio.ok_state(s jsonb) returns boolean
language plpgsql immutable set search_path = '' as $$
declare k text; r jsonb; n integer;
begin
  if jsonb_typeof(s) is distinct from 'object' or octet_length(s::text) > 1500000 then return false; end if;
  foreach k in array array['events','minutes','cash'] loop
    if jsonb_typeof(s->k) is distinct from 'array' then return false; end if;
    select count(distinct x->>'id') into n from jsonb_array_elements(s->k) x;
    if n <> jsonb_array_length(s->k) or n > 5000 then return false; end if;
    for r in select * from jsonb_array_elements(s->k) loop
      if not (gremio.ok_text(r->'id',100) and gremio.ok_date(r->'date') and gremio.ok_text(r->'owner',100)) then return false; end if;
      if k = 'events' and not coalesce(gremio.is_director(r->>'director') and gremio.ok_text(r->'title',150)
        and r->>'time' ~ '^([01]\d|2[0-3]):[0-5]\d$' and jsonb_typeof(r->'place') = 'string' and char_length(r->>'place') <= 150, false) then return false; end if;
      if k = 'minutes' and not (gremio.ok_text(r->'title',150) and gremio.ok_text(r->'text',20000)) then return false; end if;
      if k = 'cash' then
        if not coalesce(r->>'type' in ('Entrada','Saída') and gremio.ok_text(r->'description',160)
          and jsonb_typeof(r->'cents') = 'number' and r->>'cents' ~ '^\d{1,11}$', false) then return false; end if;
        if (r->>'cents')::bigint not between 1 and 99999999900 then return false; end if;
      end if;
    end loop;
  end loop;
  return true;
end $$;

-- ===== Funções que o site usa =====

create or replace function public.gremio_perfil() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id',id,'name',name,'email',email,'director',director,'role',role,'status',status)
  from gremio.members where id = gremio.session_user_id()
$$;

create or replace function public.gremio_ler() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform gremio.require_member();
  return (select jsonb_build_object('state',data,'revision',revision) from gremio.shared_data where id = 'gremio');
end $$;

create or replace function public.gremio_salvar(p_state jsonb, p_revision integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v integer;
begin
  perform gremio.require_member();
  if not gremio.ok_state(p_state) then raise exception 'Os dados enviados são inválidos.' using errcode = 'PT400'; end if;
  update gremio.shared_data
  set data = jsonb_build_object('events',p_state->'events','minutes',p_state->'minutes','cash',p_state->'cash'), revision = revision + 1
  where id = 'gremio' and revision = p_revision returning revision into v;
  if v is null then
    raise exception 'Outra pessoa atualizou os registros. Clique em Atualizar registros e tente novamente; os campos digitados serão mantidos.' using errcode = 'PT409';
  end if;
  return jsonb_build_object('revision',v);
end $$;

create or replace function public.gremio_mudar_nome(p_name text) returns void
language plpgsql security definer set search_path = '' as $$
declare m gremio.members := gremio.require_member();
begin
  if char_length(btrim(coalesce(p_name,''))) not between 2 and 100 then raise exception 'Informe seu nome completo.' using errcode = 'PT400'; end if;
  update gremio.members set name = btrim(p_name) where id = m.id;
end $$;

create or replace function public.gremio_membros() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform gremio.require_member(true);
  return coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name,'email',email,'director',director,'status',status,'role',role) order by lower(name)) from gremio.members),'[]');
end $$;

create or replace function public.gremio_alterar_membro(p_id uuid, p_action text, p_director text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me gremio.members; m gremio.members; v_code text;
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- 32 símbolos, sem I, O, 0 e 1
begin
  -- Uma mudança por vez, para dois administradores não removerem um ao outro ao mesmo tempo.
  perform pg_advisory_xact_lock(hashtext('gremio.membros'));
  me := gremio.require_member(true);
  if p_id = me.id then raise exception 'Você não pode alterar o próprio acesso. Peça a outro administrador.' using errcode = 'PT400'; end if;
  select * into m from gremio.members where id = p_id for update;
  if not found then raise exception 'Conta não encontrada. Atualize a lista.' using errcode = 'PT404'; end if;

  if p_action = 'approve' and m.status <> 'active' then
    update gremio.members set status = 'active' where id = p_id;
  elsif p_action = 'block' and m.status = 'active' then
    update gremio.members set status = 'blocked', role = 'member', reset_hash = null, reset_expires_at = null where id = p_id;
    delete from auth.sessions where user_id = p_id;
  elsif p_action = 'remove' and m.status <> 'active' then
    delete from auth.users where id = p_id;
  elsif p_action = 'promote' and m.status = 'active' then
    update gremio.members set role = 'admin' where id = p_id;
  elsif p_action = 'demote' then
    update gremio.members set role = 'member' where id = p_id;
  elsif p_action = 'director' and gremio.is_director(p_director) then
    update gremio.members set director = p_director where id = p_id;
  elsif p_action = 'reset' and m.status = 'active' then
    select string_agg(substr(v_alphabet, get_byte(b, i) % 32 + 1, 1), '') into v_code
    from (select extensions.gen_random_bytes(12) as b) r, generate_series(0,11) i;
    update gremio.members set reset_hash = encode(sha256(convert_to(v_code,'UTF8')),'hex'), reset_expires_at = now() + interval '24 hours' where id = p_id;
    return jsonb_build_object('code', substr(v_code,1,4)||'-'||substr(v_code,5,4)||'-'||substr(v_code,9,4));
  else
    raise exception 'Não foi possível alterar esta conta. Atualize a lista e tente novamente.' using errcode = 'PT409';
  end if;
  return '{}'::jsonb;
end $$;

-- O código tem 60 bits aleatórios, vale 24 horas e uma única vez; não dá para acertar por tentativa.
create or replace function public.gremio_trocar_senha(p_email text, p_code text, p_password text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_code text := regexp_replace(upper(coalesce(p_code,'')),'[^A-Z0-9]','','g');
begin
  if char_length(coalesce(p_password,'')) < 12 or octet_length(p_password) > 72 then
    raise exception 'A senha precisa ter pelo menos 12 caracteres e no máximo 72.' using errcode = 'PT400';
  end if;
  update gremio.members m set reset_hash = null, reset_expires_at = null
  from auth.users u
  where u.id = m.id and lower(u.email) = lower(btrim(p_email)) and m.status = 'active'
    and m.reset_hash = encode(sha256(convert_to(v_code,'UTF8')),'hex') and m.reset_expires_at > now()
  returning m.id into v_id;
  if v_id is null then
    raise exception 'Código inválido ou vencido. Confira o e-mail e o código, ou peça outro ao administrador.' using errcode = 'PT400';
  end if;
  update auth.users set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf',10)), updated_at = now() where id = v_id;
  delete from auth.sessions where user_id = v_id;
end $$;

-- Permissões: visitante sem login só pode usar um código de senha.
revoke all on all functions in schema gremio from public, anon, authenticated;
revoke all on function public.gremio_perfil(), public.gremio_ler(), public.gremio_salvar(jsonb,integer), public.gremio_mudar_nome(text), public.gremio_membros(), public.gremio_alterar_membro(uuid,text,text), public.gremio_trocar_senha(text,text,text) from public, anon, authenticated;
grant execute on function public.gremio_perfil(), public.gremio_ler(), public.gremio_salvar(jsonb,integer), public.gremio_mudar_nome(text), public.gremio_membros(), public.gremio_alterar_membro(uuid,text,text) to authenticated;
grant execute on function public.gremio_trocar_senha(text,text,text) to anon, authenticated;

commit;
notify pgrst, 'reload schema';
