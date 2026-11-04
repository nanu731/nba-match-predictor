# Keep optional project-local packages separate from the system R installation.
.local_library <- file.path(getwd(), ".R-library")
if (dir.exists(.local_library)) .libPaths(c(.local_library, .libPaths()))
rm(.local_library)
