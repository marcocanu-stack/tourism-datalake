-- Tabella gold mart_market_growth_contribution (dbt, transform/models/marts). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_market_growth_contribution.parquet')
