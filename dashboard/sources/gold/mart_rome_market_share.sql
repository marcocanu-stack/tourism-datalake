-- Tabella gold mart_rome_market_share (dbt, transform/models/marts, fonte Eurostat). Nessun calcolo qui: le metriche sono in dbt.
select * from read_parquet(getvariable('gold_path') || '/mart_rome_market_share.parquet')
