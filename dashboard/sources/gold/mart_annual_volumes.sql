-- Tabella gold mart_annual_volumes (dbt, transform/models/marts). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_annual_volumes.parquet')
