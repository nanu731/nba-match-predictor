# Detect changed/corrupt frozen evidence without rerunning the final test.
verify_artifacts <- function(manifest_path = "data/artifact_manifest.json") {
  if (!file.exists(manifest_path)) stop("Frozen experiment integrity manifest is missing.")
  manifest <- jsonlite::read_json(manifest_path, simplifyVector = TRUE)
  expected <- unlist(manifest$files, use.names = TRUE)
  if (!length(expected) || is.null(names(expected)) || any(!file.exists(names(expected))))
    stop("A required frozen experiment file is missing.")
  actual <- unname(tools::md5sum(names(expected)))
  changed <- names(expected)[is.na(actual) | actual != unname(expected)]
  if (length(changed)) stop("Frozen experiment integrity check failed: ", paste(changed, collapse = ", "),
    ". Restore the recorded files or design a separate experiment; no results were overwritten.")
  invisible(TRUE)
}
