library(data.table)
library(tidyverse)
library(DBI)
library(RPostgres)



con_pg <- dbConnect(
  RPostgres::Postgres(),
  host = Sys.getenv('PG_HOST'),
  port = Sys.getenv('PG_PORT'),
  dbname = Sys.getenv('PG_DBNAME'),
  user = Sys.getenv('PG_USER'),
  password = Sys.getenv('PG_PWD')
)
con_sdevm <- dbConnect(
  RPostgres::Postgres(),
  host = Sys.getenv('SDEVM_HOST'),
  port = Sys.getenv('SDEVM_PORT'),
  dbname = Sys.getenv('SDEVM_DBNAME'),
  user = Sys.getenv('SDEVM_USER'),
  password = Sys.getenv('SDEVM_PWD')
)
