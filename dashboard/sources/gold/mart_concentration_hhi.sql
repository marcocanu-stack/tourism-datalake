-- Tabella gold mart_concentration_hhi (dbt, transform/models/marts). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_concentration_hhi.parquet')
