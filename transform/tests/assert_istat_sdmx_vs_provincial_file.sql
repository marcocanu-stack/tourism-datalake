-- Coerenza tra le due fonti Istat della provincia: presenze e arrivi per paese × totale esercizi dall'API SDMX
-- e dal file provinciale per provenienza (2019→) devono coincidere. Solo avviso: le due diffusioni possono
-- essere aggiornate in momenti diversi.
{{ config(severity='warn') }}
with mov as (
    select * from {{ ref('int_istat__movimento') }} where accommodation_code = 'ALL'
)
select s.year, s.market_code, s.measure, s.obs_value as sdmx_value, p.obs_value as provincial_file_value
from mov s
join mov p
  on  p.dataset = 'provinciale_paese_tipologia'
  and p.year = s.year and p.market_code = s.market_code and p.measure = s.measure
where s.dataset = 'sdmx_annuale'
  and s.obs_value is distinct from p.obs_value
