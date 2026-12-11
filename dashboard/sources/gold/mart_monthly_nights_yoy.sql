-- Tabella gold mart_monthly_nights_yoy (dbt, transform/models/marts). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_monthly_nights_yoy.parquet')
