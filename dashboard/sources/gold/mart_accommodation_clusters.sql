-- Tabella gold mart_accommodation_clusters (dbt, transform/models/marts). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_accommodation_clusters.parquet')
