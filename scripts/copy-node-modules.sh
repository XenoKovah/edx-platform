#!/usr/bin/env bash
# Copy certain npm-installed assets from node_modules to other folders in
# edx-platform. These assets are used by certain especially-old legacy LMS & CMS
# frontends that are not set up to import from node_modules directly.
# Many of the destination folders are named "vendor", because they originally
# held vendored-in (directly-committed) libraries; once we moved most frontends
# to use NPM, we decided to keep library versions in-sync by copying to the
# former "vendor" directories.

# Enable stricter error handling.
set -euo pipefail

COL_LOG="\e[36m"  # Log/step/section color (cyan)
COL_OFF="\e[0m"   # Normal color

# Keep these as variables in case we ever want to parameterize this script's
# input or output dirs, as proposed in:
# https://github.com/openedx/wg-developer-experience/issues/150
# https://github.com/openedx/wg-developer-experience/issues/151
node_modules="node_modules"
vendor_js="common/static/common/js/vendor"
vendor_css="common/static/common/css/vendor"

# Stylized logging.
log ( ) {
	echo -e "${COL_LOG}$* $COL_OFF"
}

# Print a command (prefixed with '+') and then run it, to aid in debugging.
# This is just like `set -x`, except that `set -x` prints to STDERR, which is hidden
# by GitHub Actions logs. This functions prints to STDOUT, which is visible.
log_and_run ( ) {
    log "+$*"
    "$@"  # Joins arguments to form a command (quoting as necessary) and runs the command.
}

log "====================================================================================="
log "Copying required assets from node_modules..."
log "-------------------------------------------------------------------------------"

log "Ensuring vendor directories exist..."
log_and_run mkdir -p "$vendor_js"
log_and_run mkdir -p "$vendor_css"

log "Copying studio-frontend JS & CSS from node_modules into vendor directores..."
while read -r -d $'\0' src_file ; do
    if [[ "$src_file" = *.css ]] || [[ "$src_file" = *.css.map ]] ; then
        log_and_run cp --force "$src_file" "$vendor_css"
    else
        log_and_run cp --force "$src_file" "$vendor_js"
    fi
done < <(find "$node_modules/@edx/studio-frontend/dist" -type f -print0)

log "Copying certain JS modules from node_modules into vendor directory..."
log_and_run cp --force \
    "$node_modules/backbone.paginator/lib/backbone.paginator.js" \
    "$node_modules/backbone/backbone.js" \
    "$node_modules/bootstrap/dist/js/bootstrap.bundle.js" \
    "$node_modules/hls.js/dist/hls.js" \
    "$node_modules/jquery-migrate/dist/jquery-migrate.js" \
    "$node_modules/jquery.scrollto/jquery.scrollTo.js" \
    "$node_modules/jquery/dist/jquery.js" \
    "$node_modules/moment-timezone/builds/moment-timezone-with-data.js" \
    "$node_modules/moment/min/moment-with-locales.js" \
    "$node_modules/requirejs/require.js" \
    "$node_modules/underscore.string/dist/underscore.string.js" \
    "$node_modules/underscore/underscore.js" \
    "$node_modules/which-country/index.js" \
    "$vendor_js"

log "Copying certain JS developer modules into vendor directory..."
if [[ "${NODE_ENV:-production}" = development ]] ; then
    log_and_run cp --force "$node_modules/sinon/pkg/sinon.js" "$vendor_js"
    log_and_run cp --force "$node_modules/squirejs/src/Squire.js" "$vendor_js"
else
    # TODO: https://github.com/openedx/edx-platform/issues/31768
    # In the old implementation of this scipt (pavelib/assets.py), these two
    # developer libraries were copied into the JS vendor directory whether not
    # the build was for prod or dev. In order to exactly match the output of
    # the old script, this script will also copy them in for prod builds.
    # However, in the future, it would be good to only copy them for dev
    # builds. Furthermore, these libraries should not be `npm install`ed
    # into prod builds in the first place.
    log_and_run cp --force "$node_modules/sinon/pkg/sinon.js" "$vendor_js" || true      # "|| true" means "tolerate errors"; in this case,
    log_and_run cp --force "$node_modules/squirejs/src/Squire.js" "$vendor_js" || true  # that's "tolerate if these files don't exist."
fi

# OST2: serve MathJax from our own static files instead of a CDN. The templates
# load /static/common/js/vendor/mathjax/MathJax.js (the LMS and Studio hosts both
# serve /static/common/). Copy the combined configs, extensions, input/output jax
# and localization, with the TeX fonts only.
log "Copying MathJax into vendor directory..."
log_and_run rm -rf "$vendor_js/mathjax"
log_and_run mkdir -p "$vendor_js/mathjax/fonts/HTML-CSS"
log_and_run cp -r \
    "$node_modules/mathjax/MathJax.js" \
    "$node_modules/mathjax/LICENSE" \
    "$node_modules/mathjax/config" \
    "$node_modules/mathjax/extensions" \
    "$node_modules/mathjax/jax" \
    "$node_modules/mathjax/localization" \
    "$vendor_js/mathjax/"
log_and_run cp -r "$node_modules/mathjax/fonts/HTML-CSS/TeX" "$vendor_js/mathjax/fonts/HTML-CSS/"
log_and_run find "$vendor_js/mathjax/jax/output" -mindepth 3 -maxdepth 3 -path '*/fonts/*' ! -name TeX -exec rm -rf {} +

# OST2: the edX Bootstrap theme @imports Open Sans from Google Fonts, which put a
# request to Google on every page using the compiled CSS. Drop that @import before
# the Sass is compiled. Running this twice is harmless (Tutor runs postinstall twice).
bootstrap_fonts="$node_modules/@edx/edx-bootstrap/sass/_fonts.scss"
log "Removing the Google Fonts @import from $bootstrap_fonts..."
log_and_run sed -i '/fonts\.googleapis\.com/d' "$bootstrap_fonts"
if grep -q "googleapis" "$bootstrap_fonts"; then
    echo "ERROR: $bootstrap_fonts still references googleapis; update copy-node-modules.sh" >&2
    exit 1
fi

# OST2: prebuilt CSS from legacy packages @imports Open Sans from Google Fonts as well:
# @edx/paragon's paragon.min.css (instructor dashboard, wiki, track selection, password reset)
# and studio-frontend's bundles, copied to common/css/vendor above (the Studio unit iframe,
# container_chromeless.html, loads two of them). collectstatic also serves node_modules/@edx.
while read -r -d $'\0' legacy_css ; do
    log "Removing the Google Fonts @import from $legacy_css..."
    log_and_run sed -i -E 's#@import url\(https://fonts\.googleapis\.com/[^)]*\);?##g' "$legacy_css"
    if grep -q "fonts\.googleapis\.com" "$legacy_css"; then
        echo "ERROR: $legacy_css still references fonts.googleapis.com; update copy-node-modules.sh" >&2
        exit 1
    fi
done < <(grep -rlZF "fonts.googleapis.com" --include='*.css' "$node_modules/@edx/paragon" "$node_modules/@edx/studio-frontend" "$vendor_css" 2>/dev/null || true)

log "-------------------------------------------------------------------------------"
log " Done copying required assets from node_modules."
log "====================================================================================="

