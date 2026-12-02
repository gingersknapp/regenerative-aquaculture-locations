# Load Packages
library(terra) # raster handling
library(tidyverse)
library(tmap)
library(spData) # spatial data
library(spDataLarge) # spatial data
library(stars)
library(stringr)

# The input for this function should be a species name (character), species minmum temperature tolerance (int),
# species maximum temperature tolerance (int), species minimum depth tolerance (int), and species maximum depth 
# tolerance(int).
# Maximum depth is expected as a negative value.

# This function requires pre-cleaned rasters of sea surface temperature measurements and depth measurements, and
#  polygons of Exclusize Economic Zones in the area.  Data sources are indicated in this repository's README, and 
# data cleaning steps are documented in analysis.qmd

suitable_farming_locations <- function(species, temp_min, temp_max, depth_min, depth_max) {
    if (depth_max > 0) {
        warning ("Depths expected as negative values or 0")}

    # Categorize suitable temperatures
    sst_rcl <- matrix(c(
       -Inf, temp_min, 0,
        temp_min, temp_max, 1,
        temp_max, Inf, 0
    ), ncol = 3, byrow = TRUE)
    sst_zones <- classify(sst_mean_c, rcl = sst_rcl)
    # Categorize suitable depths
    depth_rcl <- matrix(c(
        -Inf, depth_max, 0,
        depth_max, depth_min, 1,
        depth_min, Inf, 0
    ), ncol =3, byrow = TRUE)
    depth_zones <- classify(depth_cropped, rcl = depth_rcl)

    #Create a mask to identify suitable farming areas
    suitable <- c(sst_zones, depth_zones) |> lapp(fun = function(sst, depth) sst*depth)

    suitable_zones_mask <- cellSize(suitable, unit = 'km', mask = TRUE) |> 
        mask(suitable, maskvalues = 0)

    # Make the crs of EEZ locations match crs of suitable locations
    if (crs(wc_regions) != crs(suitable)){
         sf::st_crs(wc_regions) <- terra::crs(suitable)
    }

    # Convert EEZ location data into a raster
    eez_suitable <- rasterize(wc_regions, suitable, field = 'rgn_id')

    # Calculate total area covered by suitable locations
    eez_suitable_areas <- zonal(suitable_zones_mask, eez_suitable, fun = "sum", na.rm = TRUE) |> 
        left_join(x = wc_regions, by = 'rgn_id') |> 
        mutate(rgn = str_replace_all(rgn, " ", "\n") #Format EEZ names for mapping labels
    )

    # Create polygons to map suitable farming locations
    suitable_locations <- as.polygons(suitable_zones_mask, dissolve = TRUE)

    # Map EEZs by total suitable area
    tmap_options(show.messages = FALSE,
                 show.warnings = FALSE)
    tm_basemap("Esri.OceanBasemap") +
    tm_options(component.autoscale= FALSE) +
    tm_shape(eez_suitable_areas) +
        tm_polygons(fill = 'area',
                    fill.legend = tm_legend(title = "Total Suitable Area\n(square km)"),
                    fill.scale = tm_scale_continuous(values = 'seaborn.icefire'),
                    fill_alpha = 0.5) +
        tm_text(text = 'rgn',
                size = 0.5,
                col = 'black') +
    tm_shape(suitable_locations) +
        tm_polygons(
            fill = 'red') +
    tm_compass(position = tm_pos_in("right", "top")) +
    tm_scalebar(position = tm_pos_out("center", "bottom")) +
    tm_legend(postion = tm_pos_out('right', 'center')) +
    tm_add_legend(fill = 'red',
                  title = "Suitable Locations",
                  type = 'polygons',
                  position = tm_pos_out('right', 'center')) +
    tm_title(paste("Total area per West Coast EEZ suitable\nfor", species, "farming"),
            size = 1,
            position = tm_pos_out("center", "top"))
    }