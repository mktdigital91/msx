-- Monitor de DNS: grava o resultado de todas as DNS checadas numa rodada com uma chamada só
-- (antes eram duas por DNS: atualizar o estado e registrar a checagem)
create or replace function public.monitor_gravar(p_lista jsonb) returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update dns d set
    status = x.status, falhas_seguidas = x.falhas_seguidas, latencia_ms = x.latencia_ms,
    ultima_checagem = x.ultima_checagem, ultimo_erro = x.ultimo_erro, alertado = x.alertado
  from jsonb_to_recordset(p_lista) as x(id uuid, status text, falhas_seguidas int, latencia_ms int, ultima_checagem timestamptz, ultimo_erro text, alertado boolean)
  where d.id = x.id;
  insert into dns_checks (dns_id, owner_id, ok, status_http, latencia_ms, erro)
  select x.id, x.owner_id, x.ok, x.status_http, x.ms, x.erro
  from jsonb_to_recordset(p_lista) as x(id uuid, owner_id uuid, ok boolean, status_http int, ms int, erro text);
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.monitor_gravar(jsonb) from public, anon, authenticated;
grant execute on function public.monitor_gravar(jsonb) to service_role;

-- rodada a cada 2 minutos (antes era a cada minuto)
select cron.alter_job(jobid, schedule := '*/2 * * * *') from cron.job where jobname = 'monitor-dns';
