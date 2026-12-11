-- Tabella gold mart_cluster_market_specialization (dbt, transform/models/marts). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_cluster_market_specialization.parquet')
