-- Confronto (non somma) tra fonti: Eurostat ITI43 / IT001C e Istat provincia / comune di Roma devono coincidere
-- (Eurostat riceve i dati da Istat). Solo avviso: le due fonti possono aggiornarsi in momenti diversi.
{{ config(severity='warn') }}
select e.level, e.year, e.nights as eurostat_nights, i.nights as istat_nights
from {{ ref('mart_capitals_tourism') }} e
join {{ ref('mart_annual_volumes') }} i
  on i.year = e.year and i.market_code = 'WORLD'
 and i.territory_code = case e.level when 'nuts3' then '058' when 'citta' then '058091' end
where e.capital = 'Roma' and e.level in ('nuts3', 'citta')
  and e.nights is distinct from i.nights
