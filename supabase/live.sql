-- MMF Match live : base des matchs de l'équipe garçons.
-- Séparée de l'app féminine : table à part, avec sa propre liste d'emails autorisés.
-- Les comptes de cette liste ne voient pas les données féminines (table docs),
-- et le staff féminin ne voit pas ces matchs.
--
-- À lancer une fois dans Supabase : SQL Editor > New query > coller > Run.
-- On peut le relancer sans risque (par exemple pour ajouter un email à la fin).

-- 1. Table des matchs : une ligne par match, tout le détail (joueurs, actions, chrono) dans "data".
create table if not exists public.live_matches (
  id text primary key,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid()
);

-- 2. Emails autorisés à lire et écrire les matchs (l'adjoint, toi, ...).
create table if not exists public.live_staff (
  email text primary key,
  added_at timestamptz not null default now()
);

-- 3. Fonction appelée par la page pour savoir si le compte connecté est autorisé.
create or replace function public.is_live_staff()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.live_staff
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
revoke all on function public.is_live_staff() from public, anon;
grant execute on function public.is_live_staff() to authenticated;

-- 4. Sécurité : seuls les comptes autorisés lisent et écrivent les matchs.
alter table public.live_matches enable row level security;
alter table public.live_staff enable row level security; -- aucune règle : la liste reste invisible depuis l'app
revoke all on public.live_matches from anon;
revoke all on public.live_staff from anon, authenticated;
grant select, insert, update, delete on public.live_matches to authenticated;

drop policy if exists live_select on public.live_matches;
drop policy if exists live_insert on public.live_matches;
drop policy if exists live_update on public.live_matches;
drop policy if exists live_delete on public.live_matches;
create policy live_select on public.live_matches for select to authenticated using (public.is_live_staff());
create policy live_insert on public.live_matches for insert to authenticated with check (public.is_live_staff());
create policy live_update on public.live_matches for update to authenticated using (public.is_live_staff()) with check (public.is_live_staff());
create policy live_delete on public.live_matches for delete to authenticated using (public.is_live_staff());

-- 5. Suivi en direct : le bilan se met à jour tout seul sur les autres téléphones.
do $$
begin
  alter publication supabase_realtime add table public.live_matches;
exception when duplicate_object then null;
end $$;

-- 6. Autoriser les comptes : remplace par les vrais emails, puis Run.
insert into public.live_staff (email) values
  ('email-de-l-adjoint@exemple.com'),
  ('ton-email@exemple.com')
on conflict (email) do nothing;
