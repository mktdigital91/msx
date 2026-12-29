-- Limpeza diária do cache de catálogo e do histórico do agendador.
-- Motivo: em 21/12/2026 o banco passou dos 500 MB do plano gratuito e o Supabase bloqueou o projeto (402).
-- A limpeza que a função mira faz depois de gravar um catálogo apaga o catalogo_meta, mas o DELETE das
-- linhas de catálogos grandes estourava o tempo e deixava as linhas sem dono (nunca lidas, só ocupando espaço).
-- Esta rotina roda no próprio banco, sem limite de tempo da função.
create or replace function public.limpar_catalogo() returns void
language plpgsql security definer set search_path = public as $$
begin
  -- catálogos que ninguém abriu há 3 dias: saem; voltam sozinhos do provedor no próximo acesso
  delete from catalogo_meta where em < now() - interval '3 days';
  -- linhas sem registro em catalogo_meta (o app não lê); 1 h de folga para não pegar um catálogo sendo gravado
  delete from catalogo_itens i
   where i.v < (extract(epoch from now() - interval '1 hour') * 1000)::bigint
     and not exists (select 1 from catalogo_meta m where m.chave = i.chave and m.k = i.k);
  -- versões antigas que sobraram de uma regravação interrompida
  delete from catalogo_itens i using catalogo_meta m
   where m.chave = i.chave and m.k = i.k
     and i.v < floor(extract(epoch from m.em) * 1000)::bigint;
  -- histórico do pg_cron (o monitor roda a cada minuto e enche essa tabela)
  delete from cron.job_run_details where end_time < now() - interval '2 days';
end $$;

revoke all on function public.limpar_catalogo() from public, anon, authenticated;

select cron.unschedule('limpar-catalogo') where exists (select 1 from cron.job where jobname = 'limpar-catalogo');
select cron.schedule('limpar-catalogo', '25 3 * * *', 'select public.limpar_catalogo()');
