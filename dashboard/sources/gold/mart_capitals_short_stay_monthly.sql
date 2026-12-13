-- Tabella gold mart_capitals_short_stay_monthly (dbt, transform/models/marts, fonte Eurostat). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_capitals_short_stay_monthly.parquet')
