#===============================================================================
# 0.0 Environment Setup
# 0.1 Load Relevant Libraries
library(usethis)
library(roxygen2)
library(devtools)
library(data.table)
library(tidycensus)
library(tidyverse)
library(sf)
options(scipen = 999)
set.seed(351)


# Use this function to get the 'latest' ACS Municipal GEOID (aka cosub id) for the given new year.

# Run this entire script before moving on to next steps as listed in the attached .txt file.

# 0.2 User Input for ACS Years
#~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ #
# ~~~ USER INPUT REQUIRED ~~~ #
# Add last year of ACS data you wish to update into the "years" list below

# Currently updated through 2023
# years <- c(2020,2021,2022,2023)
years <- c(2024)
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ #

# 0.3 Create function which reads in and cleans each new year of ACS data
acs_name <- function(acs_year) {
  tidycensus::get_acs(
    geography = "county subdivision",
    table = "B01001",
    year = acs_year,
    state = 25
  )  |>
    filter(variable == "B01001_001",
           !str_detect(NAME, "County subdivisions not defined")) |>
    mutate(
      NAME = gsub(pattern = " Town.*", "", NAME),
      NAME = gsub(pattern = " city.*", "", NAME),
      NAME = gsub(pattern = " town.*", "", NAME)
    ) |>
    select(GEOID, NAME) |>
    rename(muni_name = NAME) %>%
    rename_with(
      .,
      .cols = GEOID,
      .fn = function(x) {
        paste0('cosub_5y', str_sub(as.character(acs_year), start = 3, end = 4))
      }
    )
}

#===============================================================================
# 1.0 All Muni Data Keys ------------------------------------------------------
# 1.1 Loads base muni_data_keys file
# muni_data_keys_new <- read_csv("data-raw/muni_data_keys_new.csv")
muni_data_keys_new <- read_csv(paste0("data-raw/muni_data_keys_",min(years)-1,".csv"))

# 1.2 Loop which reads each new year of ACS data.
# Then appends the updated cosub_id to the base muni data keys file
for (i in years) {
  # Load current year ACS table
  tmp <- acs_name(acs_year = i)
  
  # Join current year ACS to
  muni_data_keys_new <- left_join(muni_data_keys_new, tmp, by = c("muni_name"))
  
  # Remove tmp file
  rm(tmp)
  
  # Print when finished with current year
  print(paste0("Finished updating ACS Year Ending in ", i))
}


# 1.3 Clean Parent Table and MPO fields
all_muni_data_keys <- muni_data_keys_new |>
  select(muni_id,
         muni_name,
         starts_with("cosub_5y"),
         sort(tidyselect::peek_vars())) |>
  arrange(muni_id) |>
  #Assigns MPO affiliation to municipalities
  mutate(
    rpa_name = case_when(
      rpa_name == 'Berkshire County Regional Planning Commission' ~ 'Berkshire Regional Planning Commission',
      rpa_acr == 'CCC' ~ 'Cape Cod Commission',
      .default = rpa_name
    ),
    mpo = case_when(
      muni_name == "Hanover" ~ "OCPC",
      muni_name == "Stoughton" ~ "OCPC",
      muni_name == "Pembroke" ~ "OCPC",
      muni_name == "Duxbury" ~ "OCPC",
      .default = rpa_acr
    ),
    mpo_name = case_when(
      muni_name == "Hanover" ~ "Old Colony Planning Council",
      muni_name == "Stoughton" ~ "Old Colony Planning Council",
      muni_name == "Pembroke" ~ "Old Colony Planning Council",
      muni_name == "Duxbury" ~ "Old Colony Planning Council",
      .default = rpa_name
    ),
    mpo_id = case_when(
      muni_name == "Hanover" ~ 399,
      muni_name == "Stoughton" ~ 399,
      muni_name == "Pembroke" ~ 399,
      muni_name == "Duxbury" ~ 399,
      .default = rpa_id
    ),
    subrg_full = case_when(
      !is.na(subrg_acr) ~ paste0(subrg_nm, ' Subregion (', subrg_acr, ')'),
      .default = NA)
  ) |>
  select(-c(rpa_alt)) |>
  relocate(mpo, mpo_name, mpo_id, .after = rpa_name) |> 
  relocate(subrg_full, .after = subrg_nm) |> 
  ##### ONE-TIME REVISION OF HISTORICALLY INACCURATE SUBREGION CODES #####
  mutate(subrg_id = case_when(
    subrg_acr == 'NSTF' ~ 359,
    subrg_acr == 'NSPC' ~ 358,
    .default = subrg_id
  ))

# Revise subrg_nm field to match format in ACS processing scripts - 2026-02-10

subrg <- read_csv('data-raw/subregion_names_acs.csv')

cosubs <- names(all_muni_data_keys)[grepl('cosub',names(all_muni_data_keys))]

all_muni_data_keys <- all_muni_data_keys |> 
  left_join(subrg, by='subrg_id') |> 
  mutate(subrg_nm = subregion) |> 
  relocate(cosubs, .after=muni_name) |> 
  mutate(mmc = case_when(
    muni_name %in% c('Watertown', 'Lynn') ~ 1,
    .default = mmc
  ))

fwrite(all_muni_data_keys, paste0("data-raw/muni_data_keys_",max(years),".csv"))

# Pull muni_id indicator to add to other muni-level tables
muni_id.tbl <- all_muni_data_keys |> select(muni_id, muni_name)

# Subset Tables which are collections of similarly linked variables
census_muni_keys <- all_muni_data_keys |>  select(muni_id, muni_name, starts_with("cosub"))

community_type <- all_muni_data_keys |>  select(muni_id, muni_name, cmtyp08_id, cmtyp08, cmsbt08_id, cmsbt08)

rpa_data_keys <- all_muni_data_keys |>  select(muni_id,
                                               muni_name,
                                               rpa_id,
                                               rpa_acr,
                                               rpa_name,
                                               mpo,
                                               mpo_id,
                                               mpo_name)

mapc_data_keys <- all_muni_data_keys |> select(muni_id,
                                               muni_name,
                                               mapc,
                                               mmc,
                                               nsc,
                                               subrg_id,
                                               subrg_nm,
                                               subrg_acr,
                                               subrg_alt)

mbta_data_keys <- all_muni_data_keys |>  select(muni_id,
                                                muni_name,
                                                rta_acr,
                                                rta_name,
                                                mbta,
                                                mbta14,
                                                mbta51,
                                                mbta_other,
                                                mbta_cmtyp)

# 2010 Geography Crosswalks ----
# Source: IPUMS
# 2010 Blocks to 2020 Block Crosswalk
census_xw_bl10 <- read_csv("data-raw/bl10_2020xw.csv") |>
  select(!c(ct_area, weight)) |>
  dplyr::rename(
    bl10_id = geoid10,
    huch1020p = hu_chng_p,
    popch1020p = pop_chng_p,
    huch1020 = hu_chng,
    popch1020 = pop_chng
  )
# 2010 Block Group to 2020 Block Group
census_xw_bg10 <- read_csv("data-raw/bg10_2020xw.csv") |>
  dplyr::rename(
    huch1020p = hu_chng_p,
    popch1020p = pop_chng_p,
    huch1020 = hu_chng,
    popch1020 = pop_chng
  )
# 2010 county to 2020 county
census_xw_ct10 <- read_csv("data-raw/ct10_2020xw.csv") |>
  dplyr::rename(
    huch1020p = hu_chng_p,
    popch1020p = pop_chng_p,
    huch1020 = hu_chng,
    popch1020 = pop_chng
  )
# 2010 county to 2020 county
census_xw_mu <- read_csv("data-raw/muni_2020xw.csv") |>
  select(!seq_id) |>
  janitor::clean_names() |>
  dplyr::rename(
    muni_name = basename,
    cosub_cn10 = geoid_2010,
    cosub_cn20 = geoid_2020,
    huch1020p = huch1020pc
  )

# 2020 Geography Crosswalks ----
# Source: IPUMS
#
census_xw_bl20 <- read_csv("data-raw/bl20_2010xw.csv") |>
  select(!c(ct_area, weight)) |>
  dplyr::rename(
    bl20_id = geoid20,
    huch1020p = hu_chng_p,
    popch1020p = pop_chng_p,
    huch1020 = hu_chng,
    popch1020 = pop_chng
  )
#
census_xw_bg20 <- read_csv("data-raw/bg20_2010xw.csv") |>
  rename(
    huch1020p = hu_chng_p,
    popch1020p = pop_chng_p,
    huch1020 = hu_chng,
    popch1020 = pop_chng
  )
#
census_xw_ct20 <- read_csv("data-raw/ct20_2010xw.csv") |>
  dplyr::rename(
    huch1020p = hu_chng_p,
    popch1020p = pop_chng_p,
    huch1020 = hu_chng,
    popch1020 = pop_chng
  )

# Geographic Crosswalks ----
# 1. Pure Geographic Crosswalk
# Not a one to one crosswalk for several georgraphies. USE WITH CAUTION.
# TODO:
# Add a flag for duplicate columns.
# Add a column that directs to the areal or population overlap tables.
geog_xw_2010 <- read_csv("data-raw/2010_block_to_geo_crosswalk.csv")
geog_xw_2020 <- read_csv("data-raw/2020_block_to_geo_crosswalk.csv")


# 2. Areal Overlap Table for Geographic Crosswalks
# TODO:
# Column for ranking areal overlap.
bg_muni_xw_2010 <- read_csv("data-raw/bg10_muni_1to1_areal_crosswalk.csv")
bg_muni_xw_2020 <- read_csv("data-raw/bg20_muni_1to1_areal_crosswalk.csv")
ct_muni_xw_2010 <- read_csv("data-raw/ct10_muni_1to1_areal_crosswalk.csv")
ct_muni_xw_2020 <- read_csv("data-raw/ct20_muni_1to1_areal_crosswalk.csv")
puma_muni_xw_2010 <- read_csv("data-raw/puma10_muni_many_to_one_intersect.csv")
puma_muni_xw_2020 <- read_csv("data-raw/puma20_muni_many_to_one_intersect.csv")

# 3. Population Overlap Table for Geographic Crosswalks
# TODO:
# Column for ranking population overlap.
bg_muni_pop_xw_2010 <- read_csv("data-raw/bg10_muni_1to1_pop_crosswalk.csv")
bg_muni_pop_xw_2020 <- read_csv("data-raw/bg20_muni_1to1_pop_crosswalk.csv")
ct_muni_pop_xw_2010 <- read_csv("data-raw/ct10_muni_1to1_pop_crosswalk.csv")
ct_muni_pop_xw_2020 <- read_csv("data-raw/ct20_muni_1to1_pop_crosswalk.csv")


# 4. Land-use/Land Cover Exclusion Table for Geographic Crosswalks.
# Flag for presence within a geography
# Prisons, universities, airforce bases, etc.

# Neighborhood to Municipality Crosswalk ---
nbhd_muni_xw <- read_csv("data-raw/neighborhood_muni_xw.csv") |>
  left_join(muni_id.tbl, by = c("muni_name")) |> 
  unique()

# ZIP Code to Municipality Crosswalk --- DEPRECATED
# zip_muni_xw <- read_csv("data-raw/zip_muni_xw_revised.csv")

zip_muni_one_to_many_xw <- read_csv('data-raw/hud_zip_muni_xw_MA.csv') |> 
  mutate(geoid=as.character(geoid)) |> 
  left_join(all_muni_data_keys |> select(cosub_5y24,muni_name,muni_id), by=c('geoid' = 'cosub_5y24')) |> 
  group_by(zip) |> 
  mutate(zip_cnt = n()) |> 
  ungroup() |> 
  mutate(zip_uniq = case_when(zip_cnt==1 ~ 'Unique',
                              .default = 'Non-Unique')
         ) |> 
  rename(neighborhood = city) |> 
  select(zip,zip_uniq,zip_cnt,neighborhood,muni_name,muni_id,tot_ratio,res_ratio,bus_ratio,oth_ratio) |> 
  rename(fraction_of_zipcode_residential_addresses_in_muni = res_ratio,
         fraction_of_zipcode_business_addresses_in_muni = bus_ratio,
         fraction_of_zipcode_other_addresses_in_muni = oth_ratio,
         fraction_of_zipcode_total_addresses_in_muni = tot_ratio)


# Environmental Justics Block Groups Shapefile for 2020
ej_sf <- readRDS('data-raw/environmental_justice_blockgroups_2020_shapefile.rds')

# CTPS TAZ (traffic analysis zones) boundaries for TDM23 (and previous regional travel demand models)
taz_sf <- readRDS('data-raw/taz_statewide.rds')

# Spatial object of MA municipal boundaries, clipped to the coastline
muni_coast_sf <- readRDS('data-raw/muni_coast_sf.rds')

state_coast_sf <- readRDS('data-raw/state_coast_sf.rds')

# ~~~ USER INPUT REQUIRED ~~~~ #
# If you define any new or additional tables, please add them to the list below.
usethis::use_data(
  census_muni_keys,
  all_muni_data_keys,
  community_type,
  rpa_data_keys,
  mapc_data_keys,
  mbta_data_keys,
  census_xw_bl10,
  census_xw_bg10,
  census_xw_ct10,
  census_xw_bl20,
  census_xw_bg20,
  census_xw_ct20,
  geog_xw_2010,
  geog_xw_2020,
  census_xw_mu,
  nbhd_muni_xw,
  zip_muni_one_to_many_xw,
  ej_sf,
  taz_sf,
  muni_coast_sf,
  state_coast_sf,
  bg_muni_xw_2010,
  bg_muni_xw_2020,
  ct_muni_xw_2010,
  ct_muni_xw_2020,
  bg_muni_pop_xw_2010,
  ct_muni_pop_xw_2010,
  bg_muni_pop_xw_2020,
  ct_muni_pop_xw_2020,
  puma_muni_xw_2010,
  puma_muni_xw_2020,
  overwrite = TRUE,
  internal = FALSE
)
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~ #

#Check for errors in compiling the package
devtools::document()
devtools::check()
