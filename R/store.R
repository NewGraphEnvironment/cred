# store.R — ragnar evidence-store resolution, verification and connection

#' Require a suggested package
#'
#' Mirrors the guard used in [crd_zot_src_lookup()] for `RSQLite`. The ragnar
#' stack (`ragnar`, `DBI`, `duckdb`) lives in `Suggests` rather than `Imports`
#' so that users who only run the audit workflow do not pay for a DuckDB
#' install.
#'
#' Where `ragnar` is required, it must also be at least `.crd_ragnar_min`:
#' cred is tested against that release, and older ones report a failed ingest
#' worker differently and cannot ingest into a store ragnar 0.4.0 has upgraded
#' (`research/ragnar-versions.md`). An older ragnar is refused with a
#' `cred_ragnar_too_old` error naming both versions.
#'
#' @param pkg `character` vector of package names.
#' @return `NULL`, invisibly. Called for its side effect of erroring.
#' @noRd
.crd_need <- function(pkg) {
  missing <- pkg[!vapply(pkg, requireNamespace, logical(1L), quietly = TRUE)]
  if (length(missing) > 0L) {
    stop("Package(s) required but not installed: ", paste(missing, collapse = ", "),
         "\n  Install with: pak::pak(c(", paste0("'", missing, "'", collapse = ", "), "))",
         call. = FALSE)
  }
  if ("ragnar" %in% pkg) {
    have <- .crd_ragnar_version()
    if (have < .crd_ragnar_min) {
      rlang::abort(
        paste0(
          "cred needs ragnar >= ", .crd_ragnar_min, "; ragnar ", have, " is loaded.\n",
          "  Install with: pak::pak('ragnar'), then restart R."
        ),
        class = "cred_ragnar_too_old"
      )
    }
  }
  invisible(NULL)
}

#' The oldest ragnar cred supports
#'
#' One constant for the check in `.crd_need()` and its message, and the same
#' floor as `Suggests: ragnar (>= ...)` in `DESCRIPTION` (#43).
#' @noRd
.crd_ragnar_min <- "0.4.0"

#' The ragnar this session is running
#'
#' The loaded namespace's version, not `packageVersion()`, which reads the
#' `DESCRIPTION` on disk: after an upgrade on disk, a session that already
#' loaded the old ragnar is still running the old code. A seam, so tests can
#' stand in an older version.
#' @return A `package_version`.
#' @noRd
.crd_ragnar_version <- function() {
  package_version(getNamespaceVersion("ragnar"))
}

#' Resolve the evidence-store source location
#'
#' Reads `getOption("cred.store_source")`, falling back to the
#' `CRED_STORE_SOURCE` environment variable. There is deliberately **no
#' default** — `cred` is a public package and must not carry a bucket address.
#'
#' @param source `character(1)` or `NULL`.
#' @return `character(1)` source URI with a single trailing slash.
#' @noRd
.crd_store_source <- function(source = getOption("cred.store_source")) {
  # nzchar(NA) is TRUE, so an NA source would sail past the guard below and
  # surface much later as the literal S3 URI "NAlog.json".
  if (!is.null(source) && length(source) != 1L) {
    stop("The evidence-store source must be a single string, not length ",
         length(source), ".", call. = FALSE)
  }
  if (is.null(source) || is.na(source) || !nzchar(source)) {
    source <- Sys.getenv("CRED_STORE_SOURCE")
  }
  if (is.na(source) || !nzchar(source)) {
    stop("No evidence-store source configured.\n",
         "  Set one of:\n",
         "    options(cred.store_source = \"s3://<bucket>/<prefix>/\")\n",
         "    Sys.setenv(CRED_STORE_SOURCE = \"s3://<bucket>/<prefix>/\")\n",
         "  Ask a maintainer for the value. To open a local store without\n",
         "  verifying it against the manifest, pass verify = FALSE.",
         call. = FALSE)
  }
  sub("/*$", "/", source)
}

#' Run an AWS CLI command
#'
#' Arguments are shell-quoted individually: [system2()] quotes the command but
#' pastes its arguments into a shell command line unquoted, so a path with a
#' space silently splits into several arguments and a `;` in a store name would
#' execute.
#'
#' The exit status is returned rather than discarded. `aws s3 cp` reports a
#' missing key and a nonexistent bucket identically — both exit 1 with
#' `404 ... Key "..." does not exist` — so callers that need to tell "no
#' manifest here" from "wrong bucket" must branch on status from the `s3api`
#' probes instead of parsing `cp` output.
#'
#' `clean_stdout = TRUE` routes stderr to a file instead of merging it into
#' stdout. Callers that *parse* the output must use it: `aws` writes warnings to
#' stderr while still exiting 0 (the urllib3/LibreSSL notice on macOS, IMDS
#' credential retries), and a merged stream welds those onto the value being
#' read. Such a run passes every test until the day a warning appears.
#'
#' @param args `character` vector of arguments passed to `aws`.
#' @param profile `character(1)` AWS profile name, or `""` to omit.
#' @param clean_stdout `logical(1)` keep stderr out of `out`. Default `FALSE`.
#' @return A `list` with `out` (stdout lines, plus stderr unless
#'   `clean_stdout`), `err` (stderr lines when separated) and `status`
#'   (integer exit code, `0` on success).
#' @noRd
.crd_aws <- function(args, profile = Sys.getenv("AWS_PROFILE"), clean_stdout = FALSE) {
  if (!nzchar(Sys.which("aws"))) {
    stop("The AWS CLI ('aws') was not found on PATH.\n",
         "  Install it, or supply an already-downloaded store and use verify = FALSE.",
         call. = FALSE)
  }
  if (nzchar(profile)) args <- c(args, "--profile", profile)
  args <- vapply(args, shQuote, character(1L), USE.NAMES = FALSE)

  err <- character()
  if (clean_stdout) {
    err_file <- tempfile("cred-aws-err-")
    on.exit(unlink(err_file), add = TRUE)
    out <- suppressWarnings(system2("aws", args, stdout = TRUE, stderr = err_file))
    if (file.exists(err_file)) err <- readLines(err_file, warn = FALSE)
  } else {
    out <- suppressWarnings(system2("aws", args, stdout = TRUE, stderr = TRUE))
  }
  status <- attr(out, "status")
  list(out = as.character(out), err = err,
       status = if (is.null(status)) 0L else as.integer(status))
}

#' Read the evidence-store provenance manifest
#'
#' Fetches `log.json` from the configured source. The manifest is written
#' merge-on-write: every store the bucket holds is described in the single
#' file, so a push that replaces it orphans the stores it did not push.
#'
#' @param source `character(1)` source URI, as returned by `.crd_store_source()`.
#' @param profile `character(1)` AWS profile name.
#' @return A named `list` with elements `date_updated` and `stores`.
#' @noRd
.crd_manifest_read <- function(source, profile = Sys.getenv("AWS_PROFILE")) {
  dest <- file.path(tempdir(), paste0("cred-log-", Sys.getpid(), ".json"))
  on.exit(unlink(dest), add = TRUE)

  res <- .crd_aws(c("s3", "cp", paste0(source, "log.json"), dest), profile = profile)
  if (!file.exists(dest)) {
    stop("Could not fetch the store manifest from ", source, "log.json\n  ",
         paste(res$out, collapse = "\n  "), call. = FALSE)
  }

  jsonlite::fromJSON(dest, simplifyVector = FALSE)
}

#' Extract one store's entry from a manifest
#'
#' `built_by` is inconsistently typed across existing manifest entries — a
#' bare string for some stores, an array for others — so it is normalised to a
#' character vector here rather than at every call site.
#'
#' @param manifest `list` as returned by `.crd_manifest_read()`.
#' @param name `character(1)` store name (no extension).
#' @return A named `list` describing the store.
#' @noRd
.crd_manifest_entry <- function(manifest, name) {
  entry <- manifest$stores[[name]]
  if (is.null(entry)) {
    stop("Store '", name, "' is not described in the manifest.\n",
         "  Stores available: ", paste(names(manifest$stores), collapse = ", "),
         call. = FALSE)
  }
  if (!is.null(entry$built_by)) entry$built_by <- unlist(entry$built_by, use.names = FALSE)

  # Without an md5 there is nothing to verify against, and the caller would
  # otherwise download, compare against NULL, and fail after having already
  # replaced a good local store.
  if (is.null(entry$md5) || !nzchar(entry$md5)) {
    stop("Manifest entry for '", name, "' carries no md5 -- it cannot be verified.\n",
         "  Ask whoever pushed the store to repair the manifest, or pass verify = FALSE.",
         call. = FALSE)
  }
  entry$md5 <- tolower(entry$md5)
  entry
}

#' How wide is the vector an embedder returned?
#'
#' [ragnar::embed_ollama()] returns a matrix with one row per input, so `ncol()`
#' is the width. Nothing obliges a custom embedder to do the same, and `ncol()`
#' on a bare vector is `NULL` — which the comparison downstream would then error
#' on, turning a check that is supposed to degrade quietly into a hard failure
#' at connect.
#'
#' @param x whatever an embedder returned.
#' @return `integer(1)` width, or `NA_integer_` when none can be read.
#' @noRd
.crd_embed_width <- function(x) {
  if (is.null(x)) return(NA_integer_)
  n <- if (!is.null(ncol(x))) {
    ncol(x)
  } else if (is.atomic(x)) {
    length(x)
  } else {
    NA_integer_
  }
  n <- suppressWarnings(as.integer(n))
  # A zero-width result is not a width. It is what an embedder returns when it
  # has failed without raising, and comparing it would report a mismatch whose
  # remedy ("re-pull the model") has nothing to do with the cause.
  if (length(n) != 1L || is.na(n) || n < 1L) return(NA_integer_)
  n
}

#' Where a store lives, for keying a once-per-session warning
#'
#' The `location`, not the `name`: `ragnar_store_connect()` falls back to
#' `unique_store_name()` when a store records no name, and that is a per-session
#' counter (`store_001`), so two different stores can carry one name while two
#' copies of one store at different paths cannot share a path.
#'
#' @param store a connected ragnar store, or anything at all.
#' @return `character(1)`.
#' @noRd
.crd_store_loc <- function(store = NULL) {
  loc <- tryCatch(as.character(store@location), error = function(e) NA_character_)
  # `.crd_have()` rather than `nzchar()` directly: nzchar(NA) is TRUE, so the
  # obvious non-empty test waves an NA straight through.
  if (!.crd_have(loc)) "unknown-store" else loc
}

#' Frequency key for the manifest-label disagreement warning
#'
#' The third of three schemes, and a function for the same reason
#' [.crd_store_probe_id()] is one: built inline, the only way for a test helper
#' to re-arm it was to restate it, and a restated reference is what every defect
#' in this change has been.
#'
#' Keyed on the store alone, with no reason axis: there is exactly one label
#' condition per store, so there is nothing for a reason to distinguish.
#'
#' @param store the store being checked, or `NULL`.
#' @return `character(1)` id for `rlang::warn(.frequency_id = )`.
#' @noRd
.crd_store_label_id <- function(store = NULL) {
  paste0("cred_store_model_label_", .crd_store_loc(store))
}

#' Frequency key for the connect-time "could not check" warning
#'
#' A **separate** scheme from [.crd_retrieval_fallback_id()], and that is the
#' whole point. Keyed the same way, a "could not check (connection)" emitted by
#' [crd_store_connect()] would consume the once-per-session slot that
#' [crd_search()]'s fallback warning needs for the same reason on the same
#' store — so a search run with `fallback = "bm25"` would then degrade to BM25
#' silently, which is the
#' diagnosis loss #29 exists to end, arriving from the other side.
#'
#' It lives in a function rather than inline so a test can ask the code what
#' key it uses instead of restating it. A test that rebuilds the expected key
#' from a literal cannot fail when the code's key changes — measured: it did
#' not.
#'
#' @param reason `character(1)` from [.crd_retrieval_failure()].
#' @param store the store being checked, or `NULL`.
#' @return `character(1)` id for `rlang::warn(.frequency_id = )`.
#' @noRd
.crd_store_probe_id <- function(reason, store = NULL) {
  paste0("cred_store_probe_", reason, "_", .crd_store_loc(store))
}

#' Check a connected store's embeddings against the service and the manifest
#'
#' The check [crd_store_connect()]'s md5 compare cannot perform. That compare
#' answers "is this the file the manifest describes" — stale, truncated, locally
#' rebuilt — and is structurally unable to see a store whose embedding model
#' moved underneath it, because such a store has **exactly** the bytes the
#' manifest recorded (NewGraphEnvironment/cred#30).
#'
#' The probe is the load-bearing half, and it uses the store's **own** recorded
#' embedder: `ragnar_store_connect()` does
#' `embed <- unserialize(metadata$embed_func[[1L]])`, so this is not a model
#' name reconstructed from a string, it is the function that will actually embed
#' queries against this store. Comparing its width against the store's own
#' `embedding_size` is exactly the condition that otherwise surfaces downstream
#' from [crd_search()] as a `dimension` failure: a `cred_retrieval_error_dimension`
#' error by default, a `cred_retrieval_fallback_dimension` warning under
#' `fallback = "bm25"`.
#'
#' **Width is the detectable part.** A model whose weights changed while its
#' dimension stayed the same is invisible here, and to every other check in this
#' package. The remedy text does not imply otherwise.
#'
#' Severity tracks the evidence, which is why only one tier errors:
#'
#' * **Probe ran, widths differ** — error. Semantic retrieval against this store
#'   is structurally broken, which is the same "do not trust results" severity
#'   the md5 mismatch already errors on.
#' * **Manifest label disagrees with the store's own record** — warning. The
#'   manifest's `embedding_model` comes from the pusher's environment:
#'   [.crd_store_describe()] falls back to `CRED_EMBED_MODEL` when it cannot
#'   read the store's `embed_func`. It is a label, and the weaker half of the
#'   pair.
#' * **Probe could not run** — not a mismatch at all, and not grounds to refuse
#'   a store. A dead Ollama says nothing about this file, and BM25 retrieval
#'   needs no embedding. Classified by [.crd_retrieval_failure()] and reported
#'   once per session per reason and store.
#' * **No embedder recorded, or `embedding_size` unreadable** — skipped in
#'   silence. There is nothing to compare, and the push side already warns about
#'   an unreadable size, so repeating it on every connect is noise.
#'
#' @param store a connected ragnar store.
#' @param entry `list` manifest entry for this store, or `NULL` on the
#'   `verify = FALSE` path where no manifest was read.
#' @param name `character(1)` store name, for the message.
#' @return `NULL`, invisibly. Errors on a confirmed width mismatch.
#' @noRd
.crd_check_store_embedding <- function(store, entry = NULL, name = NULL) {
  if (!.crd_have(name)) name <- basename(.crd_store_loc(store))
  meta <- .crd_store_meta_brief(store)

  # Tier 2 first, because it is the one that does not need the size.
  if (!is.null(entry) && .crd_have(entry$embedding_model) &&
        .crd_is_model_name(meta$model) &&
        !identical(.crd_model_norm(entry$embedding_model[1]),
                   .crd_model_norm(meta$model))) {
    rlang::warn(
      paste0(
        "The manifest and the store disagree about which model embedded '", name, "'.\n",
        "  the store records:  ", meta$model, "\n",
        "  the manifest says:  ", entry$embedding_model[1], "\n",
        "  The store's own record is the stronger of the two: the manifest's label\n",
        "  comes from whoever pushed it, and crd_store_push() falls back to\n",
        "  CRED_EMBED_MODEL when it cannot read the store. Results are still\n",
        "  self-consistent; what is wrong is one of the two labels."
      ),
      class = c("cred_store_model_label_mismatch", "cred_store_embedding_check"),
      .frequency = "once",
      .frequency_id = .crd_store_label_id(store)
    )
  }

  if (!.crd_have(meta$size)) return(invisible(NULL))

  embed <- tryCatch(store@embed, error = function(e) NULL)
  if (!is.function(embed)) return(invisible(NULL))

  probe <- tryCatch(embed("cred embedding width probe"), error = function(e) e)

  if (inherits(probe, "condition")) {
    reason <- .crd_retrieval_failure(probe)
    rlang::warn(
      paste0(
        "Could not check the embedding model for '", name, "' -- the probe failed.\n",
        "  This is not evidence about the store. BM25 retrieval needs no embedding\n",
        "  and is unaffected; semantic retrieval will not work until this does.\n",
        "  Cause: ", .crd_indent_cause(conditionMessage(probe)), "\n",
        .crd_embed_remedy(reason, probe, store = store, context = "connect")
      ),
      class = c(paste0("cred_store_probe_failed_", reason),
                "cred_store_probe_failed", "cred_store_embedding_check"),
      .frequency = "once",
      .frequency_id = .crd_store_probe_id(reason, store)
    )
    return(invisible(NULL))
  }

  got <- .crd_embed_width(probe)
  if (!.crd_have(got) || identical(got, as.integer(meta$size))) return(invisible(NULL))

  model_part <- if (.crd_is_model_name(meta$model)) meta$model else "unknown"
  rlang::abort(
    paste0(
      "Embedding width mismatch for '", name, "'.\n",
      "  this store holds:                  ", meta$size, "-wide embeddings",
      if (.crd_is_model_name(meta$model)) paste0(", model ", meta$model) else "", "\n",
      "  its recorded embedder now returns: ", got, "-wide\n",
      "  A connected store embeds queries with the embedder recorded inside it, so\n",
      "  the model that name resolves to on this machine is no longer the model the\n",
      "  store was built with. Semantic retrieval would answer differently while\n",
      "  looking healthy, and the md5 compare cannot see it: this store has exactly\n",
      "  the bytes the manifest recorded.\n",
      "    ollama pull ", .crd_fallback_model(store = store), "\n",
      "  or rebuild with crd_store_build(). BM25 retrieval needs no embedding and is\n",
      "  unaffected, so pass check_model = FALSE to open the store anyway, and search\n",
      "  it with crd_search(method = \"bm25\")."
    ),
    class = c("cred_store_embedding_mismatch", "cred_store_embedding_check"),
    store_size = as.integer(meta$size),
    embed_width = got,
    store_model = meta$model
  )
}


#' Open a store and run the connect-time checks on it
#'
#' One tail for every path out of [crd_store_connect()]. It had three separate
#' `return(ragnar::ragnar_store_connect(...))` sites, and a check wired into two
#' of them would leave the third — the `verify = FALSE` offline route — silently
#' unprotected while every unit test passed. A guard that one caller of a shared
#' harness misses is its own entry in `code-check.md`.
#'
#' @param local_path `character(1)` path to the `.duckdb` store.
#' @param read_only `logical(1)` passed through to ragnar.
#' @param entry `list` manifest entry, or `NULL` when none was read.
#' @param name `character(1)` store name, for messages.
#' @param check_model `logical(1)` run [.crd_check_store_embedding()].
#' @return A connected ragnar store.
#' @noRd
.crd_store_open <- function(local_path, read_only, entry = NULL, name = NULL,
                            check_model = TRUE) {
  if (!read_only) .crd_warn_upgrade(local_path, name)
  store <- ragnar::ragnar_store_connect(local_path, read_only = read_only)
  if (!isTRUE(check_model)) return(store)

  # Until #30 nothing could fail after the connect returned, so there was
  # nothing to clean up. The check needs `store@con` and `store@embed`, so it
  # has to run after, and a mismatch now errors with a live duckdb connection
  # open and unreferenced. Same `complete <- FALSE` shape crd_store_build()
  # uses. (The predicted follow-on -- that a retry under a different
  # `read_only` would then be refused -- does NOT reproduce on ragnar 0.3.0:
  # read-write then read-only on one file both succeed, measured. The leak is
  # worth closing on its own.)
  ok <- FALSE
  on.exit(
    if (!ok) try(DBI::dbDisconnect(store@con, shutdown = TRUE), silent = TRUE),
    add = TRUE
  )
  .crd_check_store_embedding(store, entry = entry, name = name)
  ok <- TRUE
  store
}

#' Say so before ragnar upgrades a store it is about to open read-write
#'
#' ragnar (>= 0.4.0) upgrades a store written in the older schema the moment it
#' connects to it read-write, whether or not anything is then written: the
#' file grows (about 1.85x on two real stores), its md5 no longer matches the
#' manifest, so the next verified connect downloads it again, and, where its
#' HNSW indexes were created by an older duckdb (1.5.6 measured, and every real
#' such store checked), its cosine and inner-product indexes go unused until the index is
#' rebuilt (`research/ragnar-versions.md`). The schema is read through a read-only
#' connection closed before ragnar opens the file, since once ragnar's connect
#' returns the upgrade is already done (#43).
#'
#' @param local_path `character(1)` path to the `.duckdb` store.
#' @param name `character(1)` store name, for the message, or `NULL`.
#' @return `NULL`, invisibly. Warns with class `cred_store_upgrade`.
#' @noRd
.crd_warn_upgrade <- function(local_path, name = NULL) {
  peek <- function() {
    con <- DBI::dbConnect(duckdb::duckdb(), local_path, read_only = TRUE)
    on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
    .crd_store_schema(con)
  }
  # A file that cannot be read this way is left for ragnar's connect to report.
  schema <- tryCatch(peek(), error = function(e) NA_character_)
  if (identical(schema, "pre-0.4.0")) {
    label <- if (is.null(name)) basename(local_path) else name
    rlang::warn(
      paste0(
        "Opening ", label, " read-write lets ragnar upgrade it in place to the schema ragnar ",
        "0.4.0 writes, whether or not anything is written. The file grows, no longer matches ",
        "the manifest's md5 (so the next verified connect downloads it again), and its cosine ",
        "and inner-product HNSW indexes may go unused until ragnar::ragnar_store_build_index(). ",
        "Open it read-only unless you mean to write to it."
      ),
      class = "cred_store_upgrade"
    )
  }
  invisible(NULL)
}

#' Connect to a ragnar evidence store, pulling and verifying it if needed
#'
#' Resolves a store by name, using the local copy when its MD5 matches the
#' shared manifest and downloading it from `source` otherwise. Verification is
#' the point: a store that is present is not thereby trustworthy, and a silent
#' local rebuild produces an artefact that looks perfectly healthy.
#'
#' **Two independent checks, because one cannot do both jobs.**
#'
#' The **MD5 compare** answers "is this the file the manifest describes" — a
#' stale copy, a truncated download, a local rebuild nobody pushed. It is
#' structurally unable to see a store whose *embedding model* has moved
#' underneath it, because that store's bytes are exactly the ones the manifest
#' recorded.
#'
#' The **embedding check** (`check_model`) is what sees that. It runs the
#' store's own recorded embedder — ragnar unserialises it out of the store — and
#' compares the width it returns against the width the store holds. A
#' disagreement is an error: semantic retrieval against such a store would
#' answer differently while looking healthy. It also compares the manifest's
#' `embedding_model` label against the store's own record, which is a warning,
#' the label being the weaker of the two.
#'
#' **What neither sees** is a model whose weights changed while its dimension
#' stayed the same. No check in this package can detect that.
#'
#' A mismatch that arises *after* a successful connect — the model re-pulled
#' mid-session, or `@embed` replaced on the store object — is outside both, and
#' still surfaces downstream from [crd_search()], as an error by default or a
#' `cred_retrieval_fallback_dimension` warning under `fallback = "bm25"`; see
#' "Diagnosing a fallback" there. So does any mismatch
#' on a store opened with `check_model = FALSE`, or one whose probe could not
#' run. The two layers are complementary, not redundant
#' (NewGraphEnvironment/cred#30).
#'
#' **The embedding check executes code recorded in the store.** `embed_func` is
#' deserialised and called. On the `verify = TRUE` paths the manifest's MD5
#' vouches for those bytes; under `verify = FALSE` nothing does. And ragnar
#' pins only the *model* into that function, not `base_url`, so for a store
#' built against Ollama the probe never leaves the machine — while a store built
#' with [ragnar::embed_openai()] or an explicit remote `base_url` makes a
#' billed third-party request on every connect. `check_model = FALSE` is the
#' opt-out.
#'
#' `source` has **no default value**. Configure it with
#' `options(cred.store_source = )` or the `CRED_STORE_SOURCE` environment
#' variable, in the shape `s3://<bucket>/<prefix>/`. Pushing a store is out of
#' scope for this package — it is a build-side operation performed rarely by
#' whoever built the store.
#'
#' @param store `character(1)` store name (e.g. `"vca_refs"`), or a path to an
#'   existing `.duckdb` file.
#' @param source `character(1)` source URI holding the stores and `log.json`.
#'   Defaults to `getOption("cred.store_source")`, then `CRED_STORE_SOURCE`.
#' @param dir `character(1)` local directory holding stores.
#'   Default `"data/rag"`. Ignored when `store` is itself a path.
#' @param profile `character(1)` AWS profile. Default `AWS_PROFILE`.
#' @param read_only `logical(1)` open the store read-only. Default `TRUE`.
#'   `FALSE` on a store written before ragnar 0.4.0 lets ragnar upgrade it in
#'   place, even if nothing is then written: the file grows, stops matching the
#'   manifest's md5, and can lose the use of its cosine and inner-product
#'   indexes until the index is rebuilt. cred warns (class `cred_store_upgrade`) before
#'   opening such a store read-write.
#' @param verify `logical(1)` check the local MD5 against the manifest.
#'   Default `TRUE`. `FALSE` opens a local store without contacting `source` —
#'   the only supported way to work without the bucket. It does **not** by
#'   itself make the call fully offline: `check_model` still probes the
#'   embedding service, which for an Ollama-built store is localhost. Pass
#'   `check_model = FALSE` as well for a call that touches nothing.
#' @param check_model `logical(1)` compare the store's embeddings against what
#'   its recorded embedder now returns, and its model label against the
#'   manifest. Default `TRUE`. A confirmed width mismatch is an **error**; pass
#'   `FALSE` to open such a store anyway, which is a reasonable thing to want —
#'   BM25 retrieval needs no embedding and is unaffected by the mismatch. Search
#'   it with `crd_search(method = "bm25")`: a default hybrid search stops on it.
#' @return A `ragnar` store object, as returned by
#'   [ragnar::ragnar_store_connect()].
#' @export
#' @examples
#' \dontrun{
#' options(cred.store_source = "s3://<bucket>/<prefix>/")
#' store <- crd_store_connect("vca_refs")
#' crd_search(store, "bankfull width regression")
#'
#' # Offline, against a store already on disk
#' crd_store_connect("vca_refs", verify = FALSE)
#' }
crd_store_connect <- function(store,
                              source = getOption("cred.store_source"),
                              dir = "data/rag",
                              profile = Sys.getenv("AWS_PROFILE"),
                              read_only = TRUE,
                              verify = TRUE,
                              check_model = TRUE) {
  chk::chk_string(store)
  chk::chk_string(dir)
  chk::chk_flag(read_only)
  chk::chk_flag(verify)
  chk::chk_flag(check_model)
  .crd_need(c("ragnar", "DBI", "duckdb"))

  if (grepl("[.]duckdb$", store)) {
    local_path <- path.expand(store)
    name <- sub("[.]duckdb$", "", basename(local_path))
  } else {
    name <- store
    local_path <- file.path(path.expand(dir), paste0(name, ".duckdb"))
  }

  if (!verify) {
    if (!file.exists(local_path)) {
      stop("Store not found locally: ", local_path,
           "\n  verify = FALSE cannot download it. Configure a source and retry.",
           call. = FALSE)
    }
    message("Opening ", local_path, " unverified (verify = FALSE).")
    # No manifest was read, so there is no entry to compare a label against --
    # but the probe does not need one, and this is the path a user reaches by
    # default when no source is configured.
    return(.crd_store_open(local_path, read_only, name = name,
                           check_model = check_model))
  }

  source <- .crd_store_source(source)
  entry <- .crd_manifest_entry(.crd_manifest_read(source, profile = profile), name)

  if (file.exists(local_path) &&
        identical(tolower(unname(tools::md5sum(local_path))), entry$md5)) {
    message("Using local ", local_path, " (md5 matches manifest; ",
            entry$documents, " docs, ", entry$chunks, " chunks).")
    return(.crd_store_open(local_path, read_only, entry = entry, name = name,
                           check_model = check_model))
  }

  if (file.exists(local_path)) {
    message("Local ", basename(local_path), " does not match the manifest -- re-downloading.")
  }

  dir.create(dirname(local_path), recursive = TRUE, showWarnings = FALSE)

  # Download to a sibling temp file and only move it into place once it
  # verifies. Writing straight to local_path would destroy a store that is
  # merely unpushed, and an interrupted transfer would leave a truncated file
  # that a later verify = FALSE call opens as though it were complete.
  part <- paste0(local_path, ".part-", Sys.getpid())
  on.exit(unlink(part), add = TRUE)

  res <- .crd_aws(c("s3", "cp", paste0(source, name, ".duckdb"), part), profile = profile)
  if (!file.exists(part)) {
    stop("Download failed for store '", name, "'.\n  ", paste(res$out, collapse = "\n  "),
         call. = FALSE)
  }

  got <- tolower(unname(tools::md5sum(part)))
  if (!identical(got, entry$md5)) {
    stop("MD5 mismatch after download for '", name, "'.\n",
         "  manifest: ", entry$md5, "\n  download: ", got, "\n",
         "  The store may be mid-push or the manifest stale -- do not trust results.\n",
         "  Any existing local store was left untouched.",
         call. = FALSE)
  }

  if (!file.rename(part, local_path)) {
    stop("Verified download could not be moved into place: ", local_path, call. = FALSE)
  }

  message("Downloaded ", name, " (", entry$documents, " docs, ", entry$chunks,
          " chunks, embedded with ", entry$embedding_model, ").")
  .crd_store_open(local_path, read_only, entry = entry, name = name,
                  check_model = check_model)
}

# Which end of each retrieval metric counts as "better", and the roster of
# metrics cred knows. Single source of truth for BOTH facts: an earlier version
# was authoritative about direction while each branch decided membership its own
# way, and the two then disagreed about the same column — the pivoted path
# dropping an unrecognised metric entirely, the long-form path scoring it in the
# wrong direction.
#
# The three distances are ragnar's full alternative set, read from
# `ragnar:::method_to_info()`, which maps every one of `cosine_distance`,
# `euclidean_distance` and `negative_inner_product` to `"ASC"`.
.crd_metric_dirs <- c(
  bm25                   = "max",
  cosine_distance        = "min",
  euclidean_distance     = "min",
  negative_inner_product = "min"
)

# Columns of a retrieval frame that are not scores. Used to spot a metric column
# cred does not know, so an unrecognised metric is still scored rather than
# silently dropped.
.crd_non_metric_cols <- c("origin", "doc_id", "chunk_id", "start", "end",
                          "context", "text", "embedding", "metric_name",
                          "metric_value")

# Direction for one metric.
#
# Unknown names default to "min", not "max": every metric ragnar offers besides
# BM25 is a distance, and all three are ASC. An unknown name is therefore far
# likelier to be another distance than a new similarity — the opposite of what
# is intuitive, which is why the evidence is recorded here rather than the
# guess.
#
# Direction only matters for a cell holding several chunks. Long-form
# `metric_value` arrives atomic, so an unrecognised metric there is scored
# correctly regardless of what this returns.
.crd_metric_direction <- function(metric) {
  if (!is.na(metric) && metric %in% names(.crd_metric_dirs)) {
    unname(.crd_metric_dirs[[metric]])
  } else {
    "min"
  }
}

#' Reduce a possibly-list retrieval column to an atomic vector
#'
#' `ragnar_retrieve()` defaults to `deoverlap = TRUE`: adjacent retrieved chunks
#' of one document are merged into a single row, and every column except
#' `origin`, `doc_id`, `start`, `end`, `context` and `text` becomes a list
#' holding one value per constituent chunk. So a cell is not a wrapper around a
#' scalar — it is a genuine per-chunk vector, and on a real corpus roughly a
#' quarter of rows carry more than one value.
#'
#' `as.numeric()` copes with a list of length-1 scalars and **errors** on a
#' multi-element one, which is why the failure looked intermittent and why a
#' `suppressWarnings()` around it could never have helped.
#'
#' `reduce` therefore has to follow the metric's own direction rather than take
#' whatever came first: the score that retrieved a merged passage is the best
#' one among its chunks. `NA` marks a chunk that this metric did not retrieve,
#' so it is dropped before reducing — taking the first element would score a row
#' on a constituent that never matched, and would report `cosine_distance` for a
#' row that does have a `bm25` score.
#'
#' No warning is emitted for a multi-element cell: it is ragnar's ordinary
#' output, and warning on it would fire on most searches.
#'
#' @param x a column from a `ragnar_retrieve*()` frame — list or atomic, or
#'   `NULL` when the column is absent.
#' @param type `character(1)` one of `"numeric"`, `"integer"`, `"character"`.
#'   Always supplied by the call site and never inferred from the data, so one
#'   character cell cannot promote a numeric column.
#' @param reduce `character(1)` how to collapse a multi-element cell:
#'   `"first"`, `"max"` or `"min"`.
#' @param n `integer(1)` or `NULL`. When given, an absent column is returned as
#'   `n` typed `NA`s instead of a zero-length vector. Retrieval frames do not
#'   carry a fixed column set — a query BM25 matches nothing on comes back with
#'   no `bm25` column at all — and a zero-length column is a tibble recycling
#'   error rather than the missing value it should be.
#' @return An atomic vector of `type`, of length `length(x)` (or `n`), with a
#'   typed `NA` wherever a cell was empty or entirely `NA`.
#' @noRd
.crd_flat <- function(x, type = c("numeric", "integer", "character"),
                      reduce = c("first", "max", "min"), n = NULL) {
  type <- match.arg(type)
  reduce <- match.arg(reduce)
  coerce <- switch(type,
                   numeric   = as.numeric,
                   integer   = as.integer,
                   character = as.character)
  na <- switch(type,
               numeric   = NA_real_,
               integer   = NA_integer_,
               character = NA_character_)

  if (is.null(x)) return(if (is.null(n)) coerce(NULL) else rep(na, n))
  # The common case: the bm25 path returns atomic columns and needs nothing.
  if (!is.list(x)) return(coerce(x))

  # Coerce ONCE over the whole column rather than once per cell. Not a
  # micro-optimisation: coercion is not suppressed here (see below), and
  # per-cell coercion would emit one "NAs introduced by coercion" warning per
  # row, where the atomic branch above emits exactly one for the vector. Making
  # the two branches differ in how loudly they report the same problem is how a
  # contract drifts.
  #
  # Warnings are deliberately NOT suppressed. The only one reachable is "NAs
  # introduced by coercion", meaning a score column holds non-numeric data —
  # and silencing it yields an all-NA `score`, precisely the silent failure
  # this function exists to end.
  cells <- lapply(x, function(cell) unlist(cell, use.names = FALSE))
  flat <- coerce(unlist(cells, use.names = FALSE))
  groups <- split(flat, rep(seq_along(cells), lengths(cells)))

  vals <- lapply(seq_along(cells), function(i) {
    v <- groups[[as.character(i)]]
    v <- v[!is.na(v)]
    # An empty cell, or one this metric never scored, is NA — not a dropped
    # row, which would shorten the column and misalign every other one, and not
    # `-Inf` from `max(numeric(0))`.
    if (length(v) == 0L) return(na)
    switch(reduce, first = v[[1L]], max = max(v), min = min(v))
  })
  coerce(unlist(vals, use.names = FALSE))
}

#' Extract a comparable score and its metric name from ragnar results
#'
#' Single-method retrieval returns long-form `metric_name`/`metric_value`
#' columns. Hybrid retrieval pivots those wider, yielding one column per metric
#' (`bm25`, `cosine_distance`) and no `metric_value` at all — so reading
#' `metric_value` unconditionally silently produces an all-`NA` score on the
#' default code path.
#'
#' The pivoted columns are **list** columns, one value per chunk merged into the
#' row, and are reduced by `.crd_flat()` in the direction that metric improves:
#' `bm25` higher is better, `cosine_distance` lower is better.
#'
#' Scores are only comparable within a metric, which is why the metric that
#' produced each score is returned alongside it rather than being discarded.
#'
#' @param res `data.frame` returned by a `ragnar_retrieve*()` function.
#' @return A `list` with numeric `score` and character `metric`, both of length
#'   `nrow(res)`.
#' @noRd
.crd_retrieval_score <- function(res) {
  n <- nrow(res)
  if ("metric_value" %in% names(res)) {
    metric <- if ("metric_name" %in% names(res)) {
      .crd_flat(res$metric_name, "character", "first")
    } else {
      rep(NA_character_, n)
    }
    # Reduce each metric in its own direction rather than assuming "max". The
    # long-form shape is what `method = "vss"` returns, and its metric is
    # `cosine_distance`, where *lower* is better — a fixed "max" would pick the
    # worst constituent, silently and with the right type. Unreachable today
    # (neither `ragnar_retrieve_bm25()` nor `_vss()` takes `deoverlap`, so
    # `metric_value` arrives atomic and `.crd_flat()` returns before consulting
    # `reduce`), which is exactly why it needs to be right now rather than when
    # it stops being dead.
    # Group by metric so each reduces in its own direction. Rows whose
    # `metric_name` is absent or NA are grouped under "" and still scored:
    # gating the loop on the metric resolving is how `metric_value` gets
    # discarded and an all-NA `score` comes back, which is the failure this
    # function exists to end rather than to reintroduce on another shape.
    score <- rep(NA_real_, n)
    for (idx in split(seq_len(n), ifelse(is.na(metric), "", metric))) {
      m <- metric[idx[[1L]]]
      score[idx] <- .crd_flat(res$metric_value[idx], "numeric",
                              .crd_metric_direction(m))
    }
    return(list(score = score, metric = metric))
  }

  # Enumerate the score columns actually present rather than only the ones in
  # the table, so a metric cred does not recognise is scored here exactly as the
  # long-form branch scores it. Membership by table alone is what let the two
  # branches answer differently for the same column.
  #
  # The type guard is the real safety net: it does not depend on
  # `.crd_non_metric_cols` being complete, so a new *character* column added
  # upstream cannot be mistaken for a score.
  cand <- setdiff(names(res), .crd_non_metric_cols)
  cand <- cand[vapply(cand, function(m) is.numeric(res[[m]]) || is.list(res[[m]]),
                      logical(1))]
  # Known metrics first, in table order, so a row scored by BM25 keeps that
  # score rather than being overwritten by a distance.
  cand <- c(intersect(names(.crd_metric_dirs), cand),
            setdiff(cand, names(.crd_metric_dirs)))

  score <- rep(NA_real_, n)
  metric <- rep(NA_character_, n)
  for (m in cand) {
    v <- .crd_flat(res[[m]], "numeric", .crd_metric_direction(m))
    take <- is.na(score) & !is.na(v)
    score[take] <- v[take]
    metric[take] <- m
  }
  list(score = score, metric = metric)
}

# Message fragments that identify a failure to reach the embedding service.
#
# Secondary to the class check in `.crd_retrieval_failure()`, not a substitute
# for it: httr2 chains the curl error's text into `conditionMessage()`, so these
# also match a wrapped condition, and they are the only route for an embedding
# provider that is not httr2-based.
.crd_conn_patterns <- paste(
  c("Failed to connect", "Could not connect", "Couldn't connect",
    "Connection refused", "Connection reset", "Connection timed out",
    "Could not resolve host", "Timeout was reached", "Operation timed out",
    "Empty reply from server"),
  collapse = "|"
)

# Message fragments that identify an embedding-width mismatch.
#
# This is the one failure with no distinguishing condition class — duckdb raises
# a plain error from its binder — so unlike the patterns above, the regex here
# is load-bearing.
#
# Both patterns describe a *size* disagreement, and neither names a function.
# `array_cosine_distance` on its own is NOT a pattern here, deliberately: duckdb
# also raises "No function matches the given name and argument types
# 'array_cosine_distance(FLOAT[2], INTEGER_LITERAL)'" when an embedder returns
# the wrong *type* or a zero-length vector, which is not a store problem at all.
# Matching the function name would prescribe "rebuild the store" off a substring
# — the same remedy-from-a-guess that #29 exists to remove. The size phrase is
# metric-agnostic in the same way (`array_distance` raises it verbatim), so
# dropping the name costs no coverage.
#
# Measured against ragnar 0.3.0 / duckdb; the premise tests in
# test-store-fallback.R pin the text so an upstream rewording fails there.
# Message fragments that identify a reply from the service, when the class that
# would have said so is gone.
#
# It can be gone: `ragnar::embed_ollama()` builds its request with
# `req_error(body = \(resp) resp_body_json(resp)$error)`, so an HTTP error whose
# body is **not JSON** — anything behind an nginx or an ALB that emits an HTML
# 502 — throws inside httr2's own error handler and arrives as a bare
# `rlang_error` with no status class left on it.
#
# Without this route such a failure lands in `unknown`, whose prescription is to
# re-download the store. That is a wrong and expensive remedy for a proxy
# hiccup, and it is the shape of defect this whole change exists to remove.
.crd_http_patterns <- "HTTP[[:space:]]+[0-9]{3}"

# The phrase Ollama's 404 body uses when a model genuinely is not installed.
#
# The STATUS says the request was refused; only the BODY says why. A 404 is also
# what a wrong path prefix returns ("404 page not found"), from a server that has
# every model you asked for — so claiming "the model is not installed" from the
# status alone asserts one boundary past the evidence.
.crd_model_absent_pattern <- 'model[[:space:]]+"[^"]+"'

.crd_dim_patterns <- paste(
  c("Array arguments must be of the same size",
    "Cannot cast array of size"),
  collapse = "|"
)

#' Classify a failure of semantic retrieval
#'
#' `crd_search(method = "hybrid")` stops, or falls back to BM25 under
#' `fallback = "bm25"`, when semantic retrieval raises, and the ways it can
#' fail need different things said about them.
#' Guessing costs more than it looks: an embedding-width mismatch means the
#' store's own recorded embedder no longer produces vectors of the width the
#' store holds, so the store is not answering the questions it appears to be —
#' reported as a connection problem that reads as nothing at all.
#'
#' Classification is by condition **class** wherever one exists, because httr2's
#' classes are stable in a way its message wording, curl's wording and the
#' user's locale are not. Only the dimension branch needs message matching.
#'
#' @param cond a condition caught from `ragnar::ragnar_retrieve()`.
#' @return `character(1)`, one of `"connection"`, `"model"`, `"service"`,
#'   `"dimension"`, `"unknown"`.
#' @noRd
.crd_retrieval_failure <- function(cond) {
  msg <- paste(conditionMessage(cond), collapse = "\n")

  # Class first. `httr2_failure` is a transport failure — the request never got
  # an answer — while `httr2_http` means the service answered and refused. They
  # are disjoint, and conflating them is how "start Ollama" ends up printed at
  # someone whose Ollama is running.
  if (inherits(cond, c("httr2_failure", "curl_error"))) return("connection")

  # Within "answered and refused", the status narrows it and the body settles
  # it. A 500, 503 or 401 has nothing to do with pulling a model; and a 404 is
  # returned both by a server missing the model and by one answering a wrong
  # path, so only the body's `model "..."` phrase establishes "not installed".
  # Classifying on the status alone would assert one boundary past the evidence
  # — the same half-step the old catch-all took.
  answered <- inherits(cond, "httr2_http") ||
    grepl(.crd_http_patterns, msg, ignore.case = TRUE)
  if (answered) {
    names_a_model <- grepl(.crd_model_absent_pattern, msg)
    if (inherits(cond, "httr2_http_404") && names_a_model) return("model")
    if (grepl("HTTP[[:space:]]+404", msg, ignore.case = TRUE) && names_a_model) {
      return("model")
    }
    return("service")
  }

  if (grepl(.crd_conn_patterns, msg, ignore.case = TRUE)) return("connection")
  if (grepl(.crd_dim_patterns, msg, ignore.case = TRUE)) return("dimension")

  # Deliberately not a guess. An unrecognised failure gets its cause reported
  # and no remedy prescribed.
  "unknown"
}

#' What a store records about its own embeddings
#'
#' Read from the store rather than from the environment, so a message can say
#' what this store actually is rather than what it ought to be.
#'
#' Every read is tolerant, and every result is length-checked by the caller:
#' this runs while a warning is being *built*, and an error raised here would
#' turn a recoverable fallback into a hard failure — strictly worse than the bug
#' being fixed. A `metadata` table without the column yields `NULL`, and
#' `as.integer(NULL)` is `integer(0)`, on which `if (is.na(x))` errors with
#' "argument is of length zero".
#'
#' @param store a connected ragnar store, or anything at all.
#' @return `list(size = , model = )`, each either a length-1 value or `NA`.
#' @noRd
.crd_store_meta_brief <- function(store) {
  out <- list(size = NA_integer_, model = NA_character_)
  if (is.null(store) || !requireNamespace("DBI", quietly = TRUE)) return(out)

  con <- tryCatch(store@con, error = function(e) NULL)
  if (is.null(con)) return(out)

  size <- tryCatch(
    as.integer(DBI::dbGetQuery(con, "SELECT embedding_size FROM metadata")$embedding_size[1]),
    error = function(e) NA_integer_
  )
  model <- tryCatch(.crd_store_model_from_meta(con), error = function(e) NA_character_)

  if (length(size) == 1L) out$size <- size
  if (length(model) == 1L) out$model <- model
  out
}

#' Is a value usable in a message?
#'
#' One place to ask "did that read give me something to print", so no branch of
#' the message builder has to remember that `is.na()` on a zero-length value
#' errors rather than returning `FALSE`.
#'
#' @param x any value.
#' @return `TRUE` when `x` is a single non-missing, non-empty value.
#' @noRd
.crd_have <- function(x) {
  length(x) == 1L && !is.na(x) && nzchar(as.character(x))
}

#' The model name to name in a remedy
#'
#' In order of how much it is actually known: the model the service itself said
#' it could not find, then the one the store records, then the package default.
#' Naming a model nothing ever asked for is how a user ends up pulling something
#' irrelevant.
#'
#' **Both** candidates are untrusted, and the first version of this guard said
#' otherwise. The name from the condition is remote text. The name the store
#' records is *also* remote text: [crd_store_connect()] downloads stores from a
#' shared bucket, so "it is local" describes where the file sits, not who wrote
#' it — and a store recording `with ' quote and; semicolon` emitted exactly that
#' into two suggested commands while the guard sat one branch away, unconsulted.
#'
#' Either way the name goes into a command the message invites the reader to
#' paste, so both go through [.crd_is_model_name()].
#'
#' @param cond the condition that was caught, or `NULL` where there is none —
#'   [.crd_check_store_embedding()]'s mismatch path has no caught condition,
#'   because the probe it is reporting on SUCCEEDED. The first tier simply has
#'   no evidence to offer then.
#' @param store the store being searched.
#' @param requested `character(1)` the model the caller explicitly asked for, or
#'   `NULL`. Sits above the hardcoded default and below both pieces of
#'   failure-specific evidence: [.crd_ollama_check()] knows which model it was
#'   told to probe, which beats guessing, and never beats the model the service
#'   itself named or the one the store records.
#' @return `character(1)`.
#' @noRd
.crd_fallback_model <- function(cond = NULL, store = NULL, requested = NULL) {
  if (!is.null(cond)) {
    msg <- paste(conditionMessage(cond), collapse = "\n")
    # Ollama's 404 body: model "nomic-embed-text" not found, try pulling it first
    hit <- regmatches(msg, regexpr('model[[:space:]]+"[^"]+"', msg))
    if (length(hit) == 1L) {
      named <- sub('^model[[:space:]]+"([^"]+)"$', "\\1", hit)
      if (.crd_have(named) && .crd_is_model_name(named)) return(named)
    }
  }
  recorded <- .crd_store_meta_brief(store)$model
  if (.crd_is_model_name(recorded)) return(recorded)
  # Validated like the other two even though it came from this session's own
  # call: the value lands in a line the message invites the reader to paste, and
  # that is a property of the line, not of how much the source is trusted.
  if (.crd_is_model_name(requested)) return(requested)
  "nomic-embed-text"
}

#' Does this look like a model name, and nothing else?
#'
#' Deliberately a whitelist. The point is not to predict what a hostile string
#' would do — the message is printed, never executed — but that a line offered
#' as "paste this" must read as the command it is. Anything carrying a quote,
#' a space or a shell metacharacter fails that regardless of intent.
#'
#' @param x `character(1)`.
#' @return `TRUE` when `x` is plausibly a model name.
#' @noRd
.crd_is_model_name <- function(x) {
  .crd_have(x) && grepl("^[A-Za-z0-9][A-Za-z0-9._:/-]{0,127}$", x)
}

#' Indent the continuation lines of a caught condition's message
#'
#' httr2 and rlang chain a cause across several lines, and the later ones arrive
#' flush left. Dropped into a message whose own lines are indented, the remedy
#' then reads as part of the cause — which defeats the point of separating them.
#'
#' @param cause `character(1)`, possibly multi-line.
#' @return `character(1)` with every line after the first indented.
#' @noRd
.crd_indent_cause <- function(cause) {
  lines <- strsplit(paste(cause, collapse = "\n"), "\n", fixed = TRUE)[[1]]
  if (length(lines) <= 1L) return(paste(lines, collapse = "\n"))
  paste(c(lines[1], paste0("         ", lines[-1])), collapse = "\n")
}

#' What to say about one embedding failure, independent of who is asking
#'
#' The remedy for a dead port does not depend on whether the caller was
#' [crd_search()] falling back, [crd_store_build()] refusing to start, or
#' [crd_store_connect()] unable to probe. Before this was shared,
#' `.crd_ollama_check()` printed `ollama serve` **and** `ollama pull` for every
#' error while `crd_search()` separated them — two accounts of the same dead
#' port, which is the thing #29 set out to remove and #30 finished.
#'
#' Each caller supplies its own opening line and appends this. The reason-to-
#' remedy mapping lives here once, so the remedies stay visible next to the
#' others they must not be confused with.
#'
#' `store` is genuinely optional: `.crd_ollama_check()` has no store, and
#' [.crd_store_meta_brief()] returns all-`NA` for `NULL`, which the `dimension`
#' branch already handles by omitting the "this store holds" line. That branch
#' is not reachable from a bare `embed_ollama()` probe anyway — the patterns it
#' matches are duckdb binder errors raised while querying a store — so no
#' caller without a store can land there in practice.
#'
#' @param reason `character(1)` from [.crd_retrieval_failure()].
#' @param cond the condition that was caught.
#' @param store the store being searched, used only to report what it records.
#' @param model `character(1)` the model the caller asked for, or `NULL`. Only
#'   used to name a model in a remedy when neither the condition nor the store
#'   names one -- see [.crd_fallback_model()].
#' @param context `character(1)` which caller is asking. Only the two
#'   store-flavoured branches read it, and only to avoid prescribing something
#'   that cannot apply: the `unknown` remedy sends a searcher to
#'   [crd_store_connect()] to rule the file out, which is nonsense said to
#'   [crd_store_build()] -- the store does not exist yet -- and circular said
#'   from inside connect itself. `"update"` is [crd_store_update()], for which
#'   a store exists but BM25 retrieval is no consolation: nothing can be added.
#'
#'   `store`-absence would be the obvious discriminator and is the wrong one:
#'   `store` is optional for every caller and the existing tests pass none while
#'   still expecting the searcher's text, so absence means "not supplied here",
#'   not "there is no store".
#' @return `character(1)` the remedy, with no trailing newline.
#' @noRd
.crd_embed_remedy <- function(reason, cond, store = NULL, model = NULL,
                              context = c("search", "build", "connect", "update")) {
  context <- match.arg(context)
  if (identical(reason, "connection")) {
    return(paste0(
      "  The embedding service did not answer. If it is not running, start it; a\n",
      "  timeout can also mean it is up and loading a model, in which case retry.\n",
      "    ollama serve && ollama pull ",
      .crd_fallback_model(cond, store, requested = model)
    ))
  }

  if (identical(reason, "model")) {
    return(paste0(
      "  The embedding service answered and refused the request, so it is running,\n",
      "  and it named the model it does not have:\n",
      "    ollama pull ", .crd_fallback_model(cond, store, requested = model)
    ))
  }

  if (identical(reason, "service")) {
    # Reachable, refusing, and not a missing model. Nothing here identifies a
    # remedy, so none is offered — the status it returned is the diagnosis.
    #
    # "it returned" rather than "above" on purpose: this text is shared with
    # `.crd_ollama_check()` and with `crd_search(method = "vss")`, and the
    # latter reports the cause as an rlang `parent`, which renders BELOW the
    # message. A deictic reference to the layout is wrong in one of the three
    # channels whichever way it points.
    return(paste0(
      "  The embedding service answered with an error, so it is running and this is\n",
      "  not a connection problem. The status it returned is all cred knows; pulling\n",
      "  a model or restarting the server may be unrelated to it."
    ))
  }

  if (identical(reason, "dimension")) {
    # A size error reached from a bare embedder probe is not a store mismatch --
    # there is no store yet -- so saying so would assert more than is known. But
    # falling through to the fallthrough was worse: it opens "cred does not
    # recognise this failure", which is false for a reason the classifier did
    # recognise.
    if (identical(context, "build")) {
      return(paste0(
        "  The embedding service reported a vector-size error. There is no store to\n",
        "  compare against yet, so this is the embedder or the model rather than a\n",
        "  store mismatch. Check what width the model returns:\n",
        "    ncol(ragnar::embed_ollama('probe', model = '",
        .crd_fallback_model(cond, store, requested = model), "'))"
      ))
    }
    meta <- .crd_store_meta_brief(store)
    # The recorded model is echoed only if it looks like one. This line is prose
    # rather than a command, so the paste hazard is not the issue here -- but the
    # value is still text out of a store pulled from a shared bucket, and
    # "records model <arbitrary string>" is both ugly and less informative than
    # saying the recorded value is not a model name, which is itself the finding.
    model_part <- if (.crd_is_model_name(meta$model)) {
      meta$model
    } else if (.crd_have(meta$model)) {
      "a value that is not a model name"
    } else {
      "unknown"
    }
    records <- if (!.crd_have(meta$size) && !.crd_have(meta$model)) {
      ""
    } else {
      paste0("  This store holds ",
             if (.crd_have(meta$size)) paste0(meta$size, "-wide") else "unknown-width",
             " embeddings and records model ", model_part, ".\n")
    }
    return(paste0(
      # The mechanism, stated as narrowly as it can be established. A connected
      # store embeds queries with its OWN recorded embedder -- ragnar
      # unserialises it out of the store -- so this is not "you queried with a
      # different model". It is that the embedder no longer returns the width
      # the store holds: the model that name resolves to on this machine is not
      # the model the store was built with, or the embedder was replaced in
      # this session.
      "  The query embedding is a different width than this store's embeddings. A\n",
      "  connected store embeds queries with the embedder recorded inside it, so\n",
      "  the model that name resolves to on this machine is no longer the model the\n",
      "  store was built with - or that embedder was replaced in this session.\n",
      "  Treat this store as unverified: a search that did\n",
      "  succeed would answer differently while looking healthy. Not a service\n",
      "  problem, and not something restarting Ollama can fix.\n",
      records,
      # Still NOT crd_store_connect(), and #30 did not change that -- it is
      # worth saying why, since #30 added a connect-time check that CAN see a
      # width mismatch.
      #
      # Three reasons the text stays as it is. The md5 half remains structurally
      # unable to see a model change, so "re-verify the file" is still the wrong
      # advice. The one-liner below gathers exactly the evidence #30's probe
      # gathers, for one HTTP call instead of a reconnect. And reaching this
      # warning at all means connect either was not asked to check or already
      # passed -- in which case the mismatch arose after it, from the
      # in-session embedder swap named two lines up, which no reconnect can
      # see. A remedy that is more expensive and covers less is not an upgrade.
      "  Compare what the store records against what the service now returns, then\n",
      "  re-pull the model or rebuild with crd_store_build():\n",
      "    ncol(ragnar::embed_ollama('probe', model = '",
      .crd_fallback_model(cond, store, requested = model), "'))"
    ))
  }

  # The fallthrough, and the one branch whose remedy is about the STORE rather
  # than the service -- so it is the one that has to know who is asking.
  if (identical(context, "build")) {
    return(paste0(
      "  cred does not recognise this failure, so no remedy is prescribed. The store\n",
      "  cannot be built without embeddings, and nothing here says why this model\n",
      "  could not produce one."
    ))
  }
  if (identical(context, "connect")) {
    return(paste0(
      "  cred does not recognise this failure, so no remedy is prescribed. Semantic\n",
      "  retrieval will not work until it does; BM25 needs no embedding and is\n",
      "  unaffected."
    ))
  }
  if (identical(context, "update")) {
    return(paste0(
      "  cred does not recognise this failure, so no remedy is prescribed. Nothing can\n",
      "  be added to the store without embeddings, and nothing here says why its\n",
      "  embedder could not produce one."
    ))
  }
  paste0(
    "  cred does not recognise this failure, so no remedy is prescribed. Semantic\n",
    "  retrieval is unavailable and the store itself may be at fault - confirm it is\n",
    "  the file the manifest describes with crd_store_connect()."
  )
}

#' Compose the fallback warning for one failure reason
#'
#' Split from the warning call so the text can be tested without catching a
#' condition. The per-reason body is [.crd_embed_remedy()], shared with the two
#' other callers that have to say something about an embedding failure; only
#' the opening two lines are specific to a `crd_search()` fallback.
#'
#' Every branch reports the underlying condition verbatim. That was the one
#' thing the pre-#29 message got right, and it is the only thing that can
#' diagnose a failure cred does not recognise.
#'
#' @param reason `character(1)` from [.crd_retrieval_failure()].
#' @param cond the condition that was caught.
#' @param store the store being searched, used only to report what it records.
#' @return `character(1)` the warning message.
#' @noRd
.crd_retrieval_fallback_msg <- function(reason, cond, store = NULL) {
  paste0(
    "Semantic retrieval failed, so crd_search() fell back to BM25.\n",
    "  Cause: ", .crd_indent_cause(conditionMessage(cond)), "\n",
    .crd_embed_remedy(reason, cond, store = store)
  )
}

#' Raise a classified error for a semantic retrieval that does not fall back
#'
#' `method = "vss"` is semantic retrieval and nothing else, so a failure there
#' is terminal. `"hybrid"` stops the same way unless the caller passed
#' `fallback = "bm25"` (#47). Erroring is right; raising the condition
#' **unclassified** was not. A
#' width-mismatched store produced a bare
#' `Binder Error: array_cosine_distance(...)` and no diagnosis at all
#' (NewGraphEnvironment/cred#30).
#'
#' The original condition is attached as an rlang `parent`, which both keeps it
#' reachable programmatically as `cnd$parent` and folds its message into
#' `conditionMessage()` of the outer condition — measured on rlang, so
#' `tryCatch(error = conditionMessage)` sees the cause and the remedy together
#' without this function restating it.
#'
#' @param cond the condition caught from the retrieval call.
#' @param store the store being searched.
#' @param method `character(1)` the method that failed, `"vss"` or `"hybrid"`.
#' @return Never returns; raises a `cred_retrieval_error` condition.
#' @noRd
.crd_retrieval_abort <- function(cond, store = NULL, method = "vss") {
  reason <- .crd_retrieval_failure(cond)
  head <- if (identical(method, "hybrid")) {
    'Semantic retrieval failed, so crd_search(method = "hybrid") stopped rather than return BM25 rows.\n'
  } else {
    'Semantic retrieval failed, and method = "vss" has no fallback.\n'
  }
  rlang::abort(
    paste0(
      head,
      .crd_embed_remedy(reason, cond, store = store), "\n",
      # Says what is true of the METHODS, not of the store. Asserting the other
      # two "still work on this store" contradicted the `unknown` remedy
      # directly above it, which says the store itself may be at fault.
      '  "hybrid" with fallback = "bm25" takes BM25 rows instead, and "bm25" needs no\n',
      "  embedding at all."
    ),
    # Subclassed by reason, in the same scheme as the fallback warning, so a
    # caller can branch on the two channels identically.
    class = c(paste0("cred_retrieval_error_", reason), "cred_retrieval_error"),
    parent = cond
  )
}

#' Frequency key for the fallback warning
#'
#' Keyed on reason **and** store. Keyed on the store alone, a dimension
#' mismatch met after a connection failure would be swallowed as a repeat —
#' the diagnosis loss of #29 arriving by another route. Keyed on the reason
#' alone, one unreachable store would silence a second one.
#'
#' The store half is its `location`, not its `name`. `ragnar_store_connect()`
#' falls back to `unique_store_name()` when the store records no name, and that
#' is a per-session counter (`store_001`), so two different stores can carry one
#' name while two copies of one store at different paths cannot share a path.
#'
#' @param reason `character(1)` from [.crd_retrieval_failure()].
#' @param store the store being searched, or `NULL`.
#' @return `character(1)` id for `rlang::warn(.frequency_id = )`.
#' @noRd
.crd_retrieval_fallback_id <- function(reason, store = NULL) {
  loc <- tryCatch(as.character(store@location), error = function(e) NA_character_)
  # `.crd_have()` rather than `nzchar()` directly: nzchar(NA) is TRUE, so the
  # obvious non-empty test waves an NA straight through.
  if (!.crd_have(loc)) loc <- "unknown-store"
  paste0("cred_retrieval_fallback_", reason, "_", loc)
}

#' Warn that semantic retrieval failed, once per session per reason and store
#'
#' @param cond the condition caught from `ragnar::ragnar_retrieve()`.
#' @param store the store being searched.
#' @return `invisible(reason)`.
#' @noRd
.crd_retrieval_fallback_warn <- function(cond, store = NULL) {
  reason <- .crd_retrieval_failure(cond)
  # The message is composed even on a call whose warning the frequency guard
  # will suppress, which costs two metadata reads on an already-open connection
  # for the dimension branch. `rlang:::needs_signal()` is not exported, so there
  # is no supported way to ask first; the reads are local and cheap enough that
  # restructuring for it would buy less than it complicates.
  rlang::warn(
    .crd_retrieval_fallback_msg(reason, cond, store = store),
    # Subclassed so a caller can act on the reason programmatically instead of
    # grepping the message, and so a test can assert which branch fired.
    class = c(paste0("cred_retrieval_fallback_", reason), "cred_retrieval_fallback"),
    # Without this the warning repeats on every call. Noise is how a warning
    # stops being read, and this is the same channel that has to carry the
    # store-mismatch case.
    .frequency = "once",
    .frequency_id = .crd_retrieval_fallback_id(reason, store)
  )
  invisible(reason)
}

#' The recorded Zotero item of each search hit's document
#'
#' @param con The store's DBI connection.
#' @param origin `character` hit origins.
#' @return A `list` of two `character` vectors parallel to `origin`,
#'   `item_key` and `library`: `NA` where the store holds no record, each
#'   distinct value joined by `/` where a document has two items.
#' @noRd
.crd_search_items <- function(con, origin) {
  na <- rep(NA_character_, length(origin))
  rec <- .crd_items_read(con)
  if (is.null(rec) || length(origin) == 0L) return(list(item_key = na, library = na))
  ids <- .crd_origin_id(origin)
  join <- function(col) {
    by_id <- vapply(split(rec[[col]], rec$origin_id), function(v) {
      v <- unique(v[!is.na(v)])
      if (length(v) == 0L) NA_character_ else paste(v, collapse = "/")
    }, character(1L))
    unname(by_id[ids])
  }
  list(item_key = join("item_key"), library = join("library"))
}

#' The PDF pages each search hit can lie on
#'
#' @param con The store's DBI connection.
#' @param origin,start,end Parallel: each hit's origin and character range.
#' @return A `list` of `page` and `page_end`, `integer` parallel to `origin`,
#'   `NA` where the store holds no pages for the document.
#' @noRd
.crd_search_pages <- function(con, origin, start, end) {
  page <- page_end <- rep(NA_integer_, length(origin))
  rec <- .crd_pages_read(con)
  if (is.null(rec) || length(origin) == 0L) return(list(page = page, page_end = page_end))
  ids <- .crd_origin_id(origin)
  for (id in intersect(unique(ids), rec$origin_id)) {
    r <- rec[rec$origin_id == id, , drop = FALSE]
    starts <- rep(NA_integer_, max(r$page))
    starts[r$page] <- r$start
    hit <- ids == id
    pr <- .crd_page_range(starts, start[hit], end[hit])
    page[hit] <- pr$page
    page_end[hit] <- pr$page_end
  }
  list(page = page, page_end = page_end)
}

#' Search a ragnar evidence store for passages supporting a claim
#'
#' Retrieves the passages most relevant to `query` and labels each with the
#' citation key of the paper it came from, so a result can be cited directly
#' rather than chased back through a file path.
#'
#' Unlike the token-overlap search in [crd_pdf_srch_clm()], which scores one
#' known source against one paraphrase, this searches an entire indexed corpus.
#'
#' `method = "hybrid"` combines semantic (vector) and lexical (BM25) retrieval
#' and needs a running Ollama instance to embed the query. When semantic
#' retrieval fails, for any reason, the search **stops with an error** by
#' default, so a keyword-only result can never be read as a semantic one. Pass
#' `fallback = "bm25"` to take BM25 rows instead: lexical retrieval needs no
#' embedding and remains effective for the numeric and parameter-level claims
#' this package exists to check. The `method` column then reports `"bm25"`.
#' `method = "bm25"` asks for keyword search outright.
#'
#' @section Diagnosing a fallback:
#' The condition is subclassed by what went wrong, so a caller can act on the
#' reason rather than grep the message. By default it is an **error** of class
#' `cred_retrieval_error_<reason>`, inheriting `cred_retrieval_error`, as
#' `method = "vss"` raises. With `fallback = "bm25"` it is a **warning** of
#' class `cred_retrieval_fallback_<reason>`, inheriting
#' `cred_retrieval_fallback`. The reasons are the same in both:
#'
#' \describe{
#'   \item{`cred_retrieval_fallback_connection`}{The embedding service could not
#'     be reached — start Ollama.}
#'   \item{`cred_retrieval_fallback_model`}{HTTP 404 **whose body names a
#'     model** — the service answered, so it *is* running, and it says it does
#'     not have that model. The body matters: a 404 is also what a wrong path
#'     prefix returns, from a server holding every model you asked for.}
#'   \item{`cred_retrieval_fallback_service`}{Any other reply from the service.
#'     It is running and erroring; the status is all cred knows, so no remedy is
#'     prescribed. Kept separate from the above precisely because pulling a model
#'     is unrelated to a 500 or a 503. This also catches an HTTP error that
#'     arrived with no status class on it, which happens when the error body is
#'     not JSON — `ragnar::embed_ollama()` parses it as JSON inside httr2's own
#'     error handler, so an HTML 502 from a reverse proxy loses the class.}
#'   \item{`cred_retrieval_fallback_dimension`}{The query embedding is a
#'     different width than the store's embeddings. A connected store embeds
#'     queries with the embedder recorded *inside it*, so this is not "you
#'     queried with a different model" — it is that the model that name resolves
#'     to on this machine is no longer the model the store was built with.
#'     **Treat the store as unverified**: a search that did succeed would answer
#'     differently while looking healthy. Compare what the store records against
#'     what the service now returns, then re-pull or rebuild with
#'     [crd_store_build()]. Restarting Ollama cannot help. Neither does
#'     reconnecting: [crd_store_connect()]'s MD5 compare cannot see a model
#'     change, and while its `check_model` probe can, reaching this warning
#'     means that probe either was not run or already passed — so the mismatch
#'     arose after the connect, and the one-line comparison the warning
#'     prescribes is both cheaper and the only one that sees it.}
#'   \item{`cred_retrieval_fallback_unknown`}{Unrecognised. The cause is
#'     reported verbatim and no remedy is prescribed.}
#' }
#'
#' The warning, under `fallback = "bm25"` only, fires once per session per
#' reason and per store, so a machine without Ollama does not emit the same
#' four lines on every call; after it, only the `method` column shows the
#' search degraded. The error fires on every call.
#'
#' @param store a ragnar store, from [crd_store_connect()] or
#'   [ragnar::ragnar_store_connect()].
#' @param query `character(1)` search text.
#' @param top_k `integer(1)` passages to retrieve **per method**. Default `5L`.
#'   Under `method = "hybrid"` the vector and lexical result sets are unioned and
#'   then adjacent chunks are merged, so the number of rows returned is neither
#'   `top_k` nor `2 * top_k` — expect somewhere between the two.
#' @param method `character(1)` one of `"hybrid"`, `"bm25"`, `"vss"`.
#' @param fallback `character(1)` what `method = "hybrid"` does when the query
#'   cannot be embedded: `"error"` (the default) stops with a
#'   `cred_retrieval_error` condition; `"bm25"` returns BM25 rows with a
#'   `cred_retrieval_fallback` warning. Ignored for `"bm25"` and `"vss"`.
#' @param zotero_dir `character(1)` Zotero data directory used to resolve
#'   citation keys. Default `"~/Zotero"`.
#' @return A [tibble][tibble::tibble] with one row per retrieved passage, with
#'   columns as below.
#'
#'   **Rows are returned in document order (`origin`, then position), not
#'   best-match first.** `ragnar_retrieve()` does not re-sort after merging
#'   overlapping chunks, and under `method = "hybrid"` neighbouring rows can
#'   carry different metrics, whose scores are not comparable — so there is no
#'   single ranking to return. To take the best passages, sort within one
#'   metric:
#'
#'   ```r
#'   res <- crd_search(store, "bankfull width regression")
#'   dplyr::arrange(dplyr::filter(res, metric == "bm25"), dplyr::desc(score))
#'   ```
#'   - `citation_key` (`character`) — BBT key, `NA` if unresolvable.
#'   - `item_key`, `library` (`character`) — the Zotero item the passage's
#'     document belongs to, as the store recorded it when the document was
#'     read: the parent item's key, and `"user"` (My Library) or a group's
#'     groupID. A key names an item only within its library, so the two
#'     together identify it. `NA` for a store built before cred recorded
#'     items, until it is rebuilt. A file that sits under two items lists
#'     both, joined by `/`. [crd_store_check()] says whether each item is
#'     still there and unchanged.
#'   - `origin` (`character`) — source path recorded in the store.
#'   - `chunk_id`, `start`, `end` (`integer`) — location within the document.
#'     A returned passage may be several adjacent chunks merged into one, in
#'     which case `chunk_id` is the first of them and `start`/`end` span them all.
#'   - `page`, `page_end` (`integer`) — the first and last page of the PDF
#'     the passage can lie on: the page in the PDF file, counted from 1, not
#'     the number printed on it. Where the pages around a passage were located
#'     in the stored text they are its pages; where one was not, the range
#'     widens to hold it. A page counts as located only where the stored text
#'     reaches its start within 30 words of the previous page's end, and those
#'     few words between (a footer, a page number, a running head) read as the
#'     earlier page. `NA` for
#'     a document not read from a PDF, and for a store built before cred
#'     recorded pages, until it is rebuilt.
#'   - `text` (`character`) — the retrieved passage, verbatim.
#'   - `score` (`numeric`) — retrieval metric value. Where a passage merges
#'     several chunks this is the best score among them: highest for `bm25`,
#'     lowest for `cosine_distance`.
#'   - `metric` (`character`) — which metric produced `score` (`"bm25"` or
#'     `"cosine_distance"`). Scores are comparable only within a metric.
#'   - `method` (`character`) — the method actually used, which differs from
#'     the request when a fallback occurred.
#' @export
#' @examples
#' \dontrun{
#' store <- crd_store_connect("vca_refs")
#' crd_search(store, "bankfull width regression drainage area precipitation")
#' }
crd_search <- function(store, query, top_k = 5L,
                       method = c("hybrid", "bm25", "vss"),
                       zotero_dir = "~/Zotero",
                       fallback = c("error", "bm25")) {
  chk::chk_string(query)
  chk::chk_whole_number(top_k)
  chk::chk_string(zotero_dir)
  method <- match.arg(method)
  fallback <- rlang::arg_match(fallback)
  .crd_need("ragnar")

  used <- method
  res <- switch(
    method,
    # Not wrapped, deliberately: BM25 needs no embedding, so the failures this
    # change is about cannot reach it, and catching here would convert a search
    # that works on a broken-embedder store into an error.
    bm25 = ragnar::ragnar_retrieve_bm25(store, query, top_k = top_k),
    # Wrapped to classify, not to fall back — there is nothing to fall back to.
    vss = tryCatch(
      ragnar::ragnar_retrieve_vss(store, query, top_k = top_k),
      error = function(e) .crd_retrieval_abort(e, store = store)
    ),
    hybrid = tryCatch(
      ragnar::ragnar_retrieve(store, query, top_k = top_k),
      error = function(e) {
        # By default a failure stops (#47): the fallback warning fires once per
        # reason and store, so later degraded calls were told only by the
        # `method` column. A caller who wants keyword rows asks for them.
        if (fallback == "error") .crd_retrieval_abort(e, store = store, method = "hybrid")
        .crd_retrieval_fallback_warn(e, store = store)
        used <<- "bm25"
        ragnar::ragnar_retrieve_bm25(store, query, top_k = top_k)
      }
    )
  )

  if (is.null(res) || nrow(res) == 0L) {
    return(tibble::tibble(citation_key = character(), item_key = character(),
                          library = character(), origin = character(),
                          chunk_id = integer(), start = integer(), end = integer(),
                          page = integer(), page_end = integer(),
                          text = character(), score = numeric(),
                          metric = character(), method = character()))
  }

  # Every column is routed through .crd_flat() rather than coerced directly.
  # `chunk_id` is a list column under hybrid retrieval and throws exactly as the
  # score columns do. `origin` is not observed as a list, but flattening it is
  # not merely defensive: .crd_zot_key_from_path() calls dirname(), which errors
  # on a list rather than degrading to NA.
  origin <- .crd_flat(res$origin, "character", "first", n = nrow(res))
  scored <- .crd_retrieval_score(res)
  items <- .crd_search_items(store@con, origin)
  start <- .crd_flat(res$start, "integer", "first", n = nrow(res))
  end <- .crd_flat(res$end, "integer", "max", n = nrow(res))
  pages <- .crd_search_pages(store@con, origin, start, end)

  # `chunk_id` takes the first constituent, matching ragnar's own
  # `start = first(start)` when it merges chunks into one row.
  tibble::tibble(
    citation_key = .crd_zot_key_from_path(origin, zotero_dir = zotero_dir),
    item_key     = items$item_key,
    library      = items$library,
    origin       = origin,
    chunk_id     = .crd_flat(res$chunk_id, "integer", "first", n = nrow(res)),
    start        = start,
    end          = end,
    page         = pages$page,
    page_end     = pages$page_end,
    text         = .crd_flat(res$text, "character", "first", n = nrow(res)),
    score        = scored$score,
    metric       = scored$metric,
    method       = used
  )
}

#' Resolve a Zotero collection to the PDFs of its members
#'
#' A collection is named by its name, or by a `parent/child` path when the name
#' alone is not unique — collection names repeat within a library as well as
#' across libraries, and taking the first match would build a store from the
#' wrong one. Only direct members are taken, not subcollections, as in Zotero's
#' default view.
#'
#' Every live PDF of a member is returned, so an appendix or the other parts of
#' a multi-part report are searchable too; byte-identical copies on one item are
#' kept once. Members that contribute nothing are returned in `left_out` with
#' the reason, rather than dropped silently.
#'
#' @param collection `character(1)` collection name or `parent/child` path.
#' @param zotero_dir `character(1)` Zotero data directory.
#' @param library As in [crd_zot_src_lookup()].
#' @return A `list`: `sources` (`citation_key`, `src_path`, one row per PDF,
#'   with its parent's identity from [.crd_zot_identity()], `item_key`,
#'   `library`, `item_version`, `item_modified`, and its `attachment_key`)
#'   and `left_out` (`citation_key`, `item`, `title`, `reason`).
#' @noRd
.crd_zot_collection_pdfs <- function(collection, zotero_dir = "~/Zotero",
                                     library = getOption("cred.zotero_library")) {
  con <- .crd_zot_connect(zotero_dir)
  on.exit(.crd_zot_disconnect(con), add = TRUE)
  lib_id <- .crd_zot_library(con, library)
  libs <- .crd_zot_libraries(con)

  colls <- RSQLite::dbGetQuery(con, "
    SELECT collectionID AS id, collectionName AS name, parentCollectionID AS parent,
           libraryID AS library_id
    FROM collections
    WHERE collectionID NOT IN (SELECT collectionID FROM deletedCollections)
  ")
  colls$path <- vapply(seq_len(nrow(colls)), function(i) {
    path <- colls$name[i]
    parent <- colls$parent[i]
    while (!is.na(parent) && parent %in% colls$id) {
      path <- paste0(colls$name[colls$id == parent], "/", path)
      parent <- colls$parent[colls$id == parent]
    }
    path
  }, character(1L))

  hit <- colls$path == collection | endsWith(colls$path, paste0("/", collection))
  if (!is.null(lib_id)) hit <- hit & colls$library_id == lib_id
  hits <- colls[hit, , drop = FALSE]
  where <- function(ids) libs$label[match(ids, libs$library_id)]

  if (nrow(hits) == 0L) {
    stop("No Zotero collection '", collection, "'",
         if (!is.null(lib_id)) paste0(" in ", where(lib_id)), ".\n",
         "  Check the name, or pass citation_keys instead.", call. = FALSE)
  }
  if (nrow(hits) > 1L) {
    spread <- if (length(unique(hits$library_id)) > 1L) "in more than one library" else
      paste("in", where(hits$library_id[1L]))
    stop("Zotero collection '", collection, "' matches ", nrow(hits), " collections, ",
         spread, ":\n", paste0("  ", hits$path, " (", where(hits$library_id), ")",
                               collapse = "\n"),
         "\n  Pass `library`, or a parent/child path that names one.", call. = FALSE)
  }

  members <- RSQLite::dbGetQuery(con, "
    SELECT i.itemID AS item_id, i.key AS item,
           (SELECT v.value FROM itemData d
              JOIN itemDataValues v ON v.valueID = d.valueID
              JOIN fields f ON f.fieldID = d.fieldID
             WHERE d.itemID = i.itemID AND f.fieldName = 'citationKey') AS citation_key,
           (SELECT v.value FROM itemData d
              JOIN itemDataValues v ON v.valueID = d.valueID
              JOIN fields f ON f.fieldID = d.fieldID
             WHERE d.itemID = i.itemID AND f.fieldName = 'title') AS title,
           i.itemID IN (SELECT itemID FROM deletedItems)    AS trashed,
           i.itemID IN (SELECT itemID FROM itemNotes)       AS note,
           i.itemID IN (SELECT itemID FROM itemAttachments) AS attachment
    FROM collectionItems ci
    JOIN items i ON i.itemID = ci.itemID
    WHERE ci.collectionID = ?
    ORDER BY i.itemID
  ", params = list(hits$id))

  if (nrow(members) == 0L) {
    stop("Zotero collection '", hits$path, "' has no items of its own. Subcollections are ",
         "not included; name one, as a parent/child path.", call. = FALSE)
  }
  members$citation_key <- as.character(members$citation_key)
  members$title <- as.character(members$title)
  members$reason <- rep(NA_character_, nrow(members))
  members$reason[members$trashed == 1L] <- "trashed"
  members$reason[is.na(members$reason) & members$note == 1L] <- "note"
  members$reason[is.na(members$reason) & members$attachment == 1L] <- "standalone attachment"
  members$reason[is.na(members$reason) & is.na(members$citation_key)] <- "no citation key"

  # Membership names the item, but at search time a chunk answers to its
  # citation key, so a key two live items share in this library would label
  # both works as one. The same refusal as every key lookup.
  keyed <- is.na(members$reason)
  if (any(keyed)) {
    shared <- .crd_zot_resolve_keys(con, unique(members$citation_key[keyed]),
                                    hits$library_id)$unresolved
    members$reason[keyed & members$citation_key %in% shared] <- "citation key shared by several items"
  }

  parents <- members[is.na(members$reason), , drop = FALSE]
  .crd_zot_pdf_sources(con, parents, members, zotero_dir)
}

#' Resolve citation keys to every live PDF of each, for a store build
#'
#' Unlike [crd_zot_src_lookup()], which takes one file per key for the audit,
#' a store takes them all; see [.crd_zot_collection_pdfs()].
#'
#' @param citation_keys `character` citation keys.
#' @inheritParams .crd_zot_collection_pdfs
#' @return As [.crd_zot_collection_pdfs()].
#' @noRd
.crd_zot_key_pdfs <- function(citation_keys, zotero_dir = "~/Zotero",
                              library = getOption("cred.zotero_library")) {
  con <- .crd_zot_connect(zotero_dir)
  on.exit(.crd_zot_disconnect(con), add = TRUE)
  lib_id <- .crd_zot_library(con, library)

  keys <- unique(citation_keys[!is.na(citation_keys)])
  resolved <- if (length(keys) > 0L) {
    .crd_zot_resolve_keys(con, keys, lib_id)
  } else {
    list(items = data.frame(citation_key = character(), item_id = integer(),
                            item_key = character()),
         unresolved = character())
  }
  # Every column built at full length: data.frame() cannot recycle a scalar
  # against a zero-length column, and any of these sets can be empty.
  row <- function(citation_key, reason, item_id = rep(NA_integer_, length(citation_key)),
                  item = rep(NA_character_, length(citation_key))) {
    data.frame(item_id = item_id, item = item, citation_key = citation_key,
               title = rep(NA_character_, length(citation_key)),
               reason = rep(reason, length(citation_key)))
  }
  parents <- row(resolved$items$citation_key, NA_character_,
                 item_id = resolved$items$item_id, item = resolved$items$item_key)
  absent <- setdiff(keys, c(parents$citation_key, resolved$unresolved))
  members <- rbind(parents, row(absent, "not found in Zotero"),
                   row(resolved$unresolved, "unresolved (see warning)"))
  .crd_zot_pdf_sources(con, parents, members, zotero_dir)
}

#' The live PDFs of some parent items, and what was left out
#'
#' @param parents `data.frame` with `item_id`, `citation_key`.
#' @param members `data.frame` with `citation_key`, `item`, `title`, `reason`
#'   (`NA` for a parent still in play).
#' @return As [.crd_zot_collection_pdfs()].
#' @noRd
.crd_zot_pdf_sources <- function(con, parents, members, zotero_dir) {
  att <- .crd_zot_attachments(con, parents$item_id, .crd_zot_pdf, zotero_dir)
  att$citation_key <- parents$citation_key[match(att$item_id, parents$item_id)]

  # Identical bytes twice on one item would be chunked and embedded twice, and
  # answer every query twice. Only within one item: the same file under two
  # keys is two citations, and dropping one would leave that key with nothing.
  md5 <- rep(NA_character_, nrow(att))
  md5[att$exists] <- unname(tools::md5sum(att$src_path[att$exists]))
  same <- ifelse(is.na(md5), NA_character_, paste(att$item_id, md5))
  att <- att[is.na(same) | !duplicated(same), , drop = FALSE]

  no_pdf <- is.na(members$reason) & !members$item_id %in% att$item_id
  members$reason[no_pdf] <- "no live PDF"

  left_out <- members[!is.na(members$reason), c("citation_key", "item", "title", "reason")]
  idn <- .crd_zot_identity(con, att$item_id)
  m <- match(att$item_id, idn$item_id)
  list(
    sources = tibble::tibble(citation_key = att$citation_key, src_path = att$src_path,
                             item_key = idn$item_key[m], library = idn$library[m],
                             attachment_key = att$attachment_key,
                             item_version = idn$item_version[m],
                             item_modified = idn$item_modified[m]),
    left_out = tibble::as_tibble(left_out)
  )
}

#' Check that Ollama can embed with the requested model
#'
#' Errors, rather than warning: [crd_store_build()] cannot produce a store
#' without embeddings, so there is nothing to degrade to.
#'
#' The remedy comes from [.crd_embed_remedy()], shared with [crd_search()]. It
#' used to be two fixed lines — `ollama serve` **and** `ollama pull` — printed
#' for every error, so a 500 from a running server was reported as something
#' starting it would fix, and the same dead port got two different accounts
#' depending on which function met it (NewGraphEnvironment/cred#30).
#'
#' The condition is kept, not just its message: `.crd_retrieval_failure()`
#' dispatches on condition **class**, and the previous version reduced the
#' error to `conditionMessage()` at the point of catching it, discarding the
#' only stable evidence there is.
#'
#' @param model `character(1)` embedding model name.
#' @param base_url `character(1)` embedding service, or `NULL` to take
#'   `ragnar::embed_ollama()`'s own default. A seam for the tests, which reach
#'   the connection branch through the real call against a refused port rather
#'   than by mocking it; duplicating ragnar's default literal here would be one
#'   more thing to drift.
#' @return `NULL`, invisibly. Errors with actionable guidance otherwise.
#' @noRd
.crd_ollama_check <- function(model, base_url = NULL) {
  args <- list("cred connectivity probe", model = model)
  if (!is.null(base_url)) args$base_url <- base_url

  cond <- tryCatch({
    do.call(ragnar::embed_ollama, args)
    NULL
  }, error = function(e) e)

  if (is.null(cond)) return(invisible(NULL))

  stop("Could not embed with Ollama model '", model, "'.\n",
       "  Cause: ", .crd_indent_cause(conditionMessage(cond)), "\n",
       .crd_embed_remedy(.crd_retrieval_failure(cond), cond, model = model,
                         context = "build"),
       call. = FALSE)
}

#' The per-document `prepare` that `crd_store_build()` hands to ragnar
#'
#' Reads, chunks and embeds one document, so that a document or a chunk that
#' cannot be handled costs that document or chunk, not the build
#' (NewGraphEnvironment/cred#35). Two failures, both measured on real PDFs:
#'
#' - **A chunk the embedding model refuses whole.** A run of `•` glyphs costs
#'   `nomic-embed-text` 2 tokens a character, and Ollama answers 400 ("the
#'   input length exceeds the context length") rather than truncating it, as
#'   it does for prose. ragnar's own worker swallows that error and the main
#'   process re-embeds with no handler, so one such chunk ended
#'   [ragnar::ragnar_store_ingest()]. Characters do not predict it — a
#'   1,887-character glyph run fails where a 2,073-character paragraph does
#'   not — so a chunk is split only when the model refuses it: a refused
#'   batch of ten is bisected to the chunk, which is halved by character range
#'   until each part embeds, and dropped, with a note, at `min_chars`. Halves
#'   of neighbouring chunks inside one glyph run can land on the same range,
#'   and ragnar's v2 store keys `embeddings` (which the `chunks` view joins) on
#'   `(doc_id, start, end)`, so a repeated range is kept once. Only a 400 that names the context length is the
#'   input's fault; any other failure (Ollama down, model missing, any other
#'   400) leaves the chunks unembedded, so ragnar's main-process embed fails as
#'   it always has and the build deletes its store rather than finishing short.
#'   ragnar turns retries off in its workers; `prepare` turns them back on (20
#'   tries within 180 s, the floor of the main process's
#'   `max(3 * n_workers, 20)`), so a 429 or 503 under parallel load is retried
#'   here rather than sent to a main-process embed that would meet the 400.
#' - **A document markitdown cannot read.** Its text for some PDFs carries a
#'   NUL, which R cannot hold. [pdftools::pdf_text()] reads those; a document
#'   neither can read is skipped with a `cred_ingest_skip` error, which ragnar
#'   turns into a warning and [.crd_store_ingest()] collects.
#'
#' **The returned function must not reach cred.** ragnar serialises `prepare`
#' to its mirai workers, and a closure whose environment chains to the cred
#' namespace is serialised as a reference to it, which a worker resolves by
#' loading the *installed* cred. So its environment is parented on
#' [baseenv()], it calls only base R and `pkg::` functions, and `embed` and
#' `read` must be self-contained too: a store's own `@embed` is, because
#' ragnar re-parents it to `baseenv()` before storing it.
#'
#' Notes go to a file of the document's own in `notes_dir`, one tab-separated
#' line each (origin, kind, detail), because a worker has no other channel
#' back: ragnar keeps only the chunks. They are held until the document's
#' outcome is known, so a split is never reported for chunks that were then
#' handed back unsplit. One file per document, not one shared file: an append
#' larger than 4 KB is more than one `write()`, and workers appending to one
#' file then splice each other's lines.
#'
#' @param embed `function(x)` returning one embedding row per input.
#' @param notes_dir `character(1)` existing directory each document's notes
#'   file is written to.
#' @param read `function(path)` returning a `ragnar::MarkdownDocument`, or
#'   `NULL` for [ragnar::read_as_markdown()].
#' @param min_chars `integer(1)` a refused part this short or shorter is
#'   dropped rather than split again.
#' @param pages `function(path)` returning the text of each PDF page, or
#'   `NULL` for [pdftools::pdf_text()]. Read for the page starts
#'   ([.crd_page_starts()]), written to a `pages-*.tsv` of the document's own
#'   in `notes_dir`, and as the fallback reader.
#' @return A `function(path)` returning `ragnar::MarkdownDocumentChunks`, with
#'   an `embedding` column unless the embedding service itself failed.
#' @noRd
.crd_ingest_prepare <- function(embed, notes_dir, read = NULL, min_chars = 64L, pages = NULL) {
  if (is.null(read)) {
    read <- eval(quote(function(path) ragnar::read_as_markdown(path)), baseenv())
  }
  if (is.null(pages)) {
    pages <- eval(quote(function(path) pdftools::pdf_text(path)), baseenv())
  }
  page_starts <- .crd_page_starts
  environment(page_starts) <- baseenv()

  prepare <- function(path) {
    held <- new.env(parent = emptyenv())
    held$lines <- character()
    note <- function(kind, detail) {
      held$lines <- c(held$lines, paste0(path, "\t", kind, "\t", gsub("[\t\r\n]+", " ", detail), "\n"))
    }
    flush <- function(kinds = NULL) {
      keep <- if (is.null(kinds)) held$lines else held$lines[grepl(paste0("\t(", paste(kinds, collapse = "|"), ")\t"), held$lines)]
      if (length(keep)) {
        out <- tempfile(paste0("notes-", Sys.getpid(), "-"), tmpdir = notes_dir, fileext = ".tsv")
        cat(paste(keep, collapse = ""), file = out)
      }
    }
    skip <- function(reason) {
      note("skipped", reason)
      flush()
      stop(structure(class = c("cred_ingest_skip", "error", "condition"),
                     list(message = reason, call = NULL)))
    }
    op <- options(ragnar.embed.req_retry = list(max_tries = 20L, max_seconds = 180))
    on.exit(options(op), add = TRUE)

    md <- tryCatch(read(path), error = function(e) e)
    pdf_pages <- NULL
    exact <- FALSE
    if (inherits(md, "error") || !nzchar(trimws(as.character(md)))) {
      why <- if (inherits(md, "error")) conditionMessage(md) else "no text"
      pdf_pages <- tryCatch(pages(path), error = function(e) e)
      if (inherits(pdf_pages, "error")) {
        skip(paste0("markdown reader: ", why, "; pdftools: ", conditionMessage(pdf_pages)))
      }
      txt <- paste(pdf_pages, collapse = "\n\n")
      if (!nzchar(trimws(txt))) skip(paste0("no text (markdown reader: ", why, "; pdftools: no text)"))
      md <- ragnar::MarkdownDocument(txt, origin = path)
      exact <- TRUE
      note("read_pdftools", why)
    }
    doc <- as.character(md)

    # Where each PDF page starts in `doc`, to a file of the document's own
    # (#56). Written now, before any return: a document whose chunks go back
    # unembedded is still ingested, by ragnar's main process. A file with no
    # pages (not a PDF) writes none, and a failure costs the pages only.
    if (is.null(pdf_pages)) pdf_pages <- tryCatch(pages(path), error = function(e) NULL)
    if (is.character(pdf_pages) && length(pdf_pages) > 0L) {
      st <- tryCatch(page_starts(doc, pdf_pages, exact = exact), error = function(e) NULL)
      if (!is.null(st)) {
        out <- tempfile(paste0("pages-", Sys.getpid(), "-"), tmpdir = notes_dir, fileext = ".tsv")
        cat(paste0(path, "\t", seq_along(st), "\t", ifelse(is.na(st), "NA", st), "\n"),
            sep = "", file = out)
      }
    }

    chunks <- tryCatch(ragnar::markdown_chunk(md), error = function(e) e)
    if (inherits(chunks, "error")) skip(paste0("chunking: ", conditionMessage(chunks)))
    context <- chunks$context
    if (is.null(context)) context <- rep("", nrow(chunks))
    context[is.na(context)] <- ""
    rows <- data.frame(start = chunks$start, end = chunks$end, context = context,
                       stringsAsFactors = FALSE)
    rows$text <- substring(doc, rows$start, rows$end)

    # What ragnar's own worker embeds for a chunk, so a store built here and
    # one built by ragnar's default prepare embed the same strings.
    input_of <- function(rows) {
      ifelse(nzchar(rows$context), paste0(rows$context, "\n", rows$text), rows$text)
    }
    refused <- function(e) {
      inherits(e, "httr2_http_400") && grepl("context length", conditionMessage(e), ignore.case = TRUE)
    }
    # `halved` is TRUE for a part of a chunk already split, so a refused chunk
    # is noted once however many halvings it takes.
    embed_rows <- function(rows, halved = FALSE) {
      emb <- tryCatch(embed(input_of(rows)), error = function(e) e)
      if (!inherits(emb, "error")) return(list(rows = rows, emb = emb))
      if (!refused(emb)) stop(emb)
      if (nrow(rows) > 1L) {
        first <- seq_len(nrow(rows) %/% 2L)
        a <- embed_rows(rows[first, , drop = FALSE], halved)
        b <- embed_rows(rows[-first, , drop = FALSE], halved)
        return(list(rows = rbind(a$rows, b$rows), emb = rbind(a$emb, b$emb)))
      }
      n <- rows$end - rows$start + 1L
      where <- sprintf("characters %d-%d", rows$start, rows$end)
      if (n <= min_chars) {
        note("chunk_dropped", paste0(where, ": ", conditionMessage(emb)))
        return(list(rows = rows[0L, , drop = FALSE], emb = NULL))
      }
      if (!halved) note("chunk_split", where)
      mid <- rows$start + n %/% 2L - 1L
      halves <- rows[c(1L, 1L), , drop = FALSE]
      halves$start <- c(rows$start, mid + 1L)
      halves$end <- c(mid, rows$end)
      halves$text <- substring(doc, halves$start, halves$end)
      embed_rows(halves, halved = TRUE)
    }

    # Batches of ten, as ragnar::embed_ollama() sends them, so a refused
    # chunk is searched for within its batch, not by re-embedding the book.
    batches <- split(seq_len(nrow(rows)), (seq_len(nrow(rows)) - 1L) %/% 10L)
    done <- tryCatch(
      lapply(batches, function(i) embed_rows(rows[i, , drop = FALSE])),
      error = function(e) e
    )
    if (inherits(done, "error")) {
      flush("read_pdftools")
      return(chunks)
    }

    rows <- do.call(rbind, lapply(done, `[[`, "rows"))
    emb <- do.call(rbind, lapply(done, `[[`, "emb"))
    if (nrow(rows) == 0L) skip("no chunk could be embedded")
    once <- !duplicated(rows[c("start", "end")])
    rows <- rows[once, , drop = FALSE]
    emb <- emb[once, , drop = FALSE]
    rownames(rows) <- NULL
    flush()
    out <- ragnar::MarkdownDocumentChunks(rows, document = md)
    out$embedding <- emb
    out
  }

  environment(prepare) <- list2env(
    list(embed = embed, notes_dir = notes_dir, read = read, min_chars = as.integer(min_chars),
         pages = pages, page_starts = page_starts),
    parent = baseenv()
  )
  prepare
}

#' Where each PDF page starts in a document's stored text
#'
#' A store keeps a document as one text and its chunks as character ranges in
#' it, so a page is known only if the position where it starts is recorded at
#' ingest (#56). The markdown reader converts the whole file at once and keeps
#' no page breaks, so each page that [pdftools::pdf_text()] reads is located
#' in that text: a run of `window` words that begins within the page's first
#' `lead` words (past a running head) and occurs exactly once in the whole
#' text marks where the page starts. Pages located out of order (a phrase
#' repeated) are dropped by keeping the longest run of pages whose positions
#' increase. Words are counted in pdftools' order, which interleaves the
#' columns of a two-column page that the stored text writes one after the
#' other, so an anchor can sit well into its page in the stored text. Each
#' start is therefore checked against the stored text: the previous page's
#' last words are located the same way (an end window within its last `lead`
#' words), and a start more than `lead` stored words after them is dropped;
#' a page too short to anchor is walked past to the page before it, with no
#' more words allowed. A page not located is `NA`,
#' and widens the range a search reports; the few words between one page's
#' located end and the next page's located start read as the earlier page.
#' The first page starts at 1.
#'
#' With `exact = TRUE` the text is the pdftools pages themselves, joined by a
#' blank line, as [.crd_ingest_prepare()] reads a PDF the markdown reader
#' cannot. Each page is then normalised as [ragnar::MarkdownDocument()]
#' normalises the whole (line breaks, trailing whitespace) and the starts are
#' summed from those lengths, checked against the stored text; on a mismatch
#' the pages are located as above.
#'
#' **Runs inside a mirai worker**, as part of `prepare`, so it calls only base
#' R, `stringr::` and `ragnar::` and reaches nothing in cred; [.crd_ingest_prepare()] gives
#' it a [baseenv()] environment.
#'
#' @param doc `character(1)` the document's stored text.
#' @param pages `character` the text of each PDF page, in order.
#' @param exact `logical(1)` whether `doc` is `pages` joined by a blank line.
#' @param window,lead `integer(1)` words in an anchor, and how far into a page
#'   an anchor may begin.
#' @return `integer`, one start per page (1-based character position in
#'   `doc`), `NA` for a page not located.
#' @noRd
.crd_page_starts <- function(doc, pages, exact = FALSE, window = 8L, lead = 30L) {
  n <- length(pages)
  if (n == 0L) return(integer())
  if (exact) {
    norm <- vapply(pages, function(p) as.character(ragnar::MarkdownDocument(p, origin = "page")),
                   character(1L), USE.NAMES = FALSE)
    if (identical(paste(norm, collapse = "\n\n"), doc)) {
      return(as.integer(cumsum(c(1L, nchar(norm[-n]) + 2L))))
    }
  }
  # stringr (ICU), not gregexpr(perl = TRUE): on a book's UTF-8 text the
  # latter and regmatches() took 30 s each, where this takes a tenth of one.
  words <- function(x) {
    loc <- stringr::str_locate_all(x, "[\\p{L}\\p{N}]+")[[1L]]
    list(w = tolower(stringr::str_sub(x, loc[, 1L], loc[, 2L])), at = as.integer(loc[, 1L]))
  }
  d <- words(doc)
  out <- rep(NA_integer_, n)
  out[1L] <- 1L
  nd <- length(d$w)
  if (nd < window) return(out)
  gram <- function(w, from) {
    do.call(paste, lapply(0:(window - 1L), function(i) w[from + i]))
  }
  starts <- seq_len(nd - window + 1L)
  g <- gram(d$w, starts)
  once <- !(duplicated(g) | duplicated(g, fromLast = TRUE))
  # Every candidate window of every page, matched in one call: match() hashes
  # its table on each call, and the document's windows number in the 100,000s.
  # A page's start windows begin within its first `lead` words; its end
  # windows end within its last `lead` words.
  cand <- lapply(seq_len(n), function(p) {
    pw <- words(pages[p])$w
    m <- length(pw) - window + 1L
    if (m < 1L) return(NULL)
    first <- seq_len(min(lead, m))
    last <- seq.int(max(1L, m - lead + 1L), m)
    data.frame(page = p, from = c(first, last),
               end = rep(c(FALSE, TRUE), c(length(first), length(last))),
               gram = gram(pw, c(first, last)))
  })
  cand <- do.call(rbind, cand)
  start_k <- end_k <- rep(NA_integer_, n)
  if (!is.null(cand) && nrow(cand) > 0L) {
    cand$k <- match(cand$gram, g)
    cand <- cand[!is.na(cand$k) & once[cand$k], , drop = FALSE]
    # A page starts at its earliest unique start window, and its located text
    # ends at the last word of its latest unique end window.
    st <- cand[!cand$end & cand$page > 1L, , drop = FALSE]
    st <- st[order(st$page, st$from), , drop = FALSE]
    st <- st[!duplicated(st$page), , drop = FALSE]
    start_k[st$page] <- st$k
    en <- cand[cand$end, , drop = FALSE]
    en <- en[order(en$page, -en$from), , drop = FALSE]
    en <- en[!duplicated(en$page), , drop = FALSE]
    end_k[en$page] <- en$k + window - 1L
    out[st$page] <- d$at[st$k]
  }
  # A start counts only where the stored text reaches it within `lead` words
  # of the previous page's located end. Words are counted in pdftools' order
  # on the page, which can interleave columns that the stored text writes one
  # after the other, so an anchor near the top of a page by pdftools can sit a
  # column into it here; checked against the stored text, it cannot.
  # A page too short to anchor (a figure, a blank page) is walked past to the
  # page before it; the first page's text begins the document. The allowance
  # stays `lead` stored words whatever was walked past: a word count taken from
  # pdftools would let a page's own words through where the reader dropped the
  # short page's text.
  nw <- vapply(pages, function(x) length(words(x)$w), integer(1L), USE.NAMES = FALSE)
  for (p in seq_len(n)[-1L]) {
    if (is.na(out[p])) next
    q <- p - 1L
    while (q >= 1L && nw[q] < window) q <- q - 1L
    prev_end <- if (q == 0L) 0L else end_k[q]
    gap <- start_k[p] - prev_end - 1L
    if (is.na(gap) || gap < 0L || gap > lead) out[p] <- NA_integer_
  }
  # The longest run of located pages whose starts increase; the rest are NA.
  at <- which(!is.na(out))
  if (length(at) > 1L) {
    v <- out[at]
    len <- rep(1L, length(v))
    prev <- rep(0L, length(v))
    for (i in seq_along(v)[-1L]) {
      j <- which(v[seq_len(i - 1L)] < v[i])
      if (length(j) > 0L) {
        best <- j[which.max(len[j])]
        len[i] <- len[best] + 1L
        prev[i] <- best
      }
    }
    keep <- integer()
    i <- which.max(len)
    while (i > 0L) {
      keep <- c(i, keep)
      i <- prev[i]
    }
    out[at[-keep]] <- NA_integer_
  }
  out
}

#' The PDF pages a passage can lie on, from where its document's pages start
#'
#' A passage from `start` to `end` lies on pages from the last located page
#' that starts at or before `start`, through the page before the first
#' located page that starts after `end` (or the last page). Where every page
#' around it is located, that is exactly its page or pages.
#'
#' @param starts `integer` one start per page, in page order, `NA` where not
#'   located (from [.crd_page_starts()]); the first page is never `NA`.
#' @param start,end `integer`, parallel: passages' character positions.
#' @return A `list` of `page` and `page_end`, `integer` parallel to `start`;
#'   `NA` where `starts` is empty.
#' @noRd
.crd_page_range <- function(starts, start, end) {
  if (length(starts) == 0L || is.na(starts[1L])) {
    na <- rep(NA_integer_, length(start))
    return(list(page = na, page_end = na))
  }
  pg <- which(!is.na(starts))
  at <- starts[pg]
  # The located page each position falls in; 0 (before the first) is page 1.
  i_lo <- pmax(findInterval(start, at), 1L)
  i_hi <- pmax(findInterval(end, at), 1L)
  lo <- pg[i_lo]
  hi <- ifelse(i_hi >= length(pg), length(starts), pg[pmin(i_hi + 1L, length(pg))] - 1L)
  na <- is.na(start) | is.na(end)
  lo[na] <- NA_integer_
  hi[na] <- NA_integer_
  list(page = as.integer(lo), page_end = as.integer(pmax(hi, lo)))
}

#' Read the notes `.crd_ingest_prepare()`'s workers wrote
#'
#' Parsed field by field rather than with `strsplit()`, which drops a trailing
#' empty field.
#'
#' @param notes_dir `character(1)` the directory the notes files are in.
#' @return A [tibble][tibble::tibble] with `origin`, `kind`, `detail`.
#' @noRd
.crd_ingest_notes <- function(notes_dir) {
  files <- sort(list.files(notes_dir, pattern = "^notes-.*[.]tsv$", full.names = TRUE))
  lines <- unlist(lapply(files, readLines, warn = FALSE, encoding = "UTF-8"), use.names = FALSE)
  if (is.null(lines)) lines <- character()
  lines <- lines[nzchar(lines)]
  rest <- sub("^[^\t]*\t", "", lines)
  tibble::tibble(
    origin = sub("\t.*$", "", lines),
    kind = sub("\t.*$", "", rest),
    detail = sub("^[^\t]*\t", "", rest)
  )
}

#' Read the page starts `.crd_ingest_prepare()`'s workers wrote
#'
#' @param notes_dir `character(1)` the directory the pages files are in.
#' @return A [tibble][tibble::tibble] with `origin`, `page` and `start`
#'   (`integer`, `NA` for a page not located).
#' @noRd
.crd_ingest_pages <- function(notes_dir) {
  files <- sort(list.files(notes_dir, pattern = "^pages-.*[.]tsv$", full.names = TRUE))
  lines <- unlist(lapply(files, readLines, warn = FALSE, encoding = "UTF-8"), use.names = FALSE)
  if (is.null(lines)) lines <- character()
  lines <- lines[nzchar(lines)]
  start <- sub("^.*\t", "", lines)
  rest <- sub("\t[^\t]*$", "", lines)
  tibble::tibble(
    origin = sub("\t[^\t]*$", "", rest),
    page = as.integer(sub("^.*\t", "", rest)),
    start = suppressWarnings(as.integer(ifelse(start == "NA", NA_character_, start)))
  )
}

#' Ingest documents into a store, past the ones that cannot be read or embedded
#'
#' Runs [ragnar::ragnar_store_ingest()] with [.crd_ingest_prepare()], embedding
#' with the store's own `@embed` so no chunk can be embedded by a different
#' model than the store records.
#'
#' ragnar (>= 0.4.0) reports a document that failed in a worker as a
#' `ragnar_ingest_worker_error` warning with a `path` field, and records it in
#' the `ingest_summary` attribute of the store it returns: one row per input
#' path, with `status` `"error"` and the worker's `message`. Every such
#' warning that carries a path is muffled, so a failure shows up as an entry
#' in `skipped` (and the build's "Skipped" warning) rather than as ragnar's
#' warning. The reason is `prepare`'s note where it left one
#' (`cred_ingest_skip`, a fallback that also failed) and the summary's message
#' where it did not (a worker that crashed). The `documents` table, not the
#' summary, decides what was ingested.
#'
#' Releases before 0.4.0 re-raised the worker's error with its class instead,
#' which needed a second handler; cred no longer supports them (#43).
#'
#' @param store A `DuckDBRagnarStore` open for writing.
#' @param paths `character` document paths.
#' @param read As in [.crd_ingest_prepare()].
#' @param progress `logical(1)` passed to ragnar. Default `FALSE`;
#'   [crd_store_build()] and [crd_store_update()] pass their own `progress`.
#'   ragnar 0.4.0 prints each origin literally (#49).
#' @param build_index `logical(1)` passed to ragnar. [crd_store_update()]
#'   passes `FALSE` and builds the index on its compacted copy instead.
#' @param pages As in [.crd_ingest_prepare()].
#' @return A `list`: `ingested` (paths now in the store), `skipped`
#'   (`origin`, `reason`), `notes` (`origin`, `kind`, `detail`: fallback
#'   reads, split and dropped chunks) and `pages` (`origin`, `page`, `start`,
#'   for the ingested documents only).
#' @noRd
.crd_store_ingest <- function(store, paths, read = NULL, progress = FALSE, build_index = TRUE,
                              pages = NULL) {
  notes_dir <- tempfile("cred-ingest-")
  dir.create(notes_dir)
  on.exit(unlink(notes_dir, recursive = TRUE), add = TRUE)
  prepare <- .crd_ingest_prepare(store@embed, notes_dir, read = read, pages = pages)

  res <- withCallingHandlers(
    ragnar::ragnar_store_ingest(store, paths, prepare = prepare, progress = progress,
                                build_index = build_index),
    ragnar_ingest_worker_error = function(w) {
      if (is.character(w$path) && length(w$path) == 1L && !is.na(w$path)) {
        invokeRestart("muffleWarning")
      }
    }
  )
  ing_summary <- attr(res, "ingest_summary")
  if (!is.data.frame(ing_summary)) {
    ing_summary <- tibble::tibble(path = character(), status = character(), message = character())
  }

  notes <- .crd_ingest_notes(notes_dir)
  paths <- unique(paths)
  docs <- DBI::dbGetQuery(store@con, "SELECT origin FROM documents")$origin
  said <- notes[notes$kind == "skipped", , drop = FALSE]
  unsaid <- setdiff(paths, c(docs, said$origin))
  # ragnar's message for a worker that failed; for any other path the documents
  # table lacks, the status ragnar recorded, so the reason never points at a
  # warning that was not raised.
  row <- match(unsaid, ing_summary$path)
  unsaid_reason <- as.character(ifelse(
    !is.na(row) & ing_summary$status[row] %in% "error" & !is.na(ing_summary$message[row]),
    ing_summary$message[row],
    paste0("not ingested; ragnar reported status ",
           ifelse(is.na(row) | is.na(ing_summary$status[row]), "none", ing_summary$status[row]))
  ))
  pages <- .crd_ingest_pages(notes_dir)
  list(
    ingested = paths[paths %in% docs],
    skipped = tibble::tibble(
      origin = c(said$origin, unsaid),
      reason = c(said$detail, unsaid_reason)
    ),
    notes = notes[notes$kind != "skipped", , drop = FALSE],
    pages = pages[pages$origin %in% docs, , drop = FALSE]
  )
}

#' Name a document by where it sits in Zotero, not on this machine
#'
#' A store records each `origin` as the absolute path the file had where the
#' store was built, so the same Zotero file has a different origin on every
#' machine whose data directory is elsewhere. A file Zotero holds is named by
#' its `storage/<attachment key>/<file name>` tail instead, which is the same
#' everywhere. A linked file has no such tail, and keeps its whole path.
#'
#' Read from the path text alone, with the attachment-key rule of
#' [.crd_zot_key_from_path()], because an origin written on another machine
#' carries a data directory this one does not know.
#'
#' @param paths `character` document paths or store origins.
#' @return `character`, parallel to `paths`.
#' @noRd
.crd_origin_id <- function(paths) {
  key <- basename(dirname(paths))
  stored <- grepl("^[A-Z0-9]{8}$", key) & basename(dirname(dirname(paths))) == "storage"
  out <- paths
  out[stored] <- paste("storage", key[stored], basename(paths[stored]), sep = "/")
  out
}

#' Read and write the md5 a store records for each of its sources
#'
#' ragnar keeps a document's text, not the file it came from, so a PDF whose
#' bytes changed under the same path cannot be told from an unchanged one by
#' anything in ragnar's tables. [crd_store_build()] and [crd_store_update()]
#' therefore keep their own table in the store, `cred_sources`, holding the
#' md5 of each ingested file by [.crd_origin_id()].
#'
#' `NULL` and an empty record are different answers: `NULL` is a store built
#' before records existed, whose documents' files are unknown.
#'
#' @param con A writable DBI connection to the store.
#' @param origin_id,md5 `character`, parallel. A write replaces the whole
#'   record.
#' @return `.crd_sources_read()`: a `data.frame` (`origin_id`, `md5`), or
#'   `NULL` when the store has no record.
#' @noRd
.crd_sources_read <- function(con) {
  if (!DBI::dbExistsTable(con, "cred_sources")) return(NULL)
  DBI::dbGetQuery(con, "SELECT origin_id, md5 FROM cred_sources")
}

#' @rdname .crd_sources_read
#' @noRd
.crd_sources_write <- function(con, origin_id, md5) {
  if (length(origin_id) != length(md5)) {
    stop("The source record needs one md5 per origin.", call. = FALSE)
  }
  if (anyDuplicated(origin_id)) {
    stop("The source record holds each origin once; repeated: ",
         paste(unique(origin_id[duplicated(origin_id)]), collapse = ", "), call. = FALSE)
  }
  rec <- data.frame(origin_id = as.character(origin_id), md5 = as.character(md5))
  DBI::dbWithTransaction(con, {
    DBI::dbExecute(con, "CREATE OR REPLACE TABLE cred_sources (origin_id VARCHAR PRIMARY KEY, md5 VARCHAR NOT NULL)")
    if (nrow(rec) > 0L) DBI::dbAppendTable(con, "cred_sources", rec)
  })
  invisible(rec)
}

# The columns of `cred_items`, as its table is created.
.crd_items_cols <- c(
  origin_id      = "VARCHAR NOT NULL",
  item_key       = "VARCHAR",
  library        = "VARCHAR",
  attachment_key = "VARCHAR",
  item_version   = "INTEGER",
  item_modified  = "VARCHAR"
)

#' Read and write the Zotero item each stored document belongs to
#'
#' A document's origin names its attachment, which is the most changeable
#' thing in a Zotero library: attach the same PDF again and its key changes.
#' The work it belongs to is its parent item, named by key and library
#' together, since a key is unique only within one library (#53). So
#' [crd_store_build()] and [crd_store_update()] keep `cred_items` in the
#' store: by [.crd_origin_id()], the parent's `item_key` and `library`, the
#' `attachment_key`, and the parent's `item_version` and `item_modified` as
#' they were when the document was read, which [crd_store_check()] compares
#' with Zotero now. A file one item holds has one row; a file that sits under
#' two items (a linked file) has one per item.
#'
#' @param con A DBI connection to the store, writable for the write.
#' @param items `data.frame` with the columns of `.crd_items_cols`. A write
#'   replaces the whole record.
#' @return `.crd_items_read()`: a `data.frame`, or `NULL` for a store with no
#'   record.
#' @noRd
.crd_items_read <- function(con) {
  if (!DBI::dbExistsTable(con, "cred_items")) return(NULL)
  DBI::dbGetQuery(con, paste("SELECT", paste(names(.crd_items_cols), collapse = ", "),
                             "FROM cred_items ORDER BY origin_id, item_key"))
}

#' @rdname .crd_items_read
#' @noRd
.crd_items_write <- function(con, items) {
  cols <- names(.crd_items_cols)
  if (!all(cols %in% names(items))) {
    stop("The item record needs the columns ", paste(cols, collapse = ", "), call. = FALSE)
  }
  items <- data.frame(origin_id = as.character(items$origin_id),
                      item_key = as.character(items$item_key),
                      library = as.character(items$library),
                      attachment_key = as.character(items$attachment_key),
                      item_version = as.integer(items$item_version),
                      item_modified = as.character(items$item_modified))
  if (anyNA(items$origin_id)) stop("The item record needs an origin on every row.", call. = FALSE)
  key <- paste(items$origin_id, items$item_key, items$library, sep = "\r")
  if (anyDuplicated(key)) {
    stop("The item record holds each document's item once; repeated: ",
         paste(unique(items$origin_id[duplicated(key)]), collapse = ", "), call. = FALSE)
  }
  ddl <- paste(names(.crd_items_cols), unname(.crd_items_cols), collapse = ", ")
  DBI::dbWithTransaction(con, {
    DBI::dbExecute(con, paste0("CREATE OR REPLACE TABLE cred_items (", ddl, ")"))
    if (nrow(items) > 0L) DBI::dbAppendTable(con, "cred_items", items)
  })
  invisible(items)
}

#' An empty item record, typed as `cred_items` is
#' @noRd
.crd_items_empty <- function() {
  data.frame(origin_id = character(), item_key = character(), library = character(),
             attachment_key = character(), item_version = integer(), item_modified = character())
}

#' The item record of some resolved sources
#'
#' @param src Sources from [.crd_store_sources()].
#' @return A `data.frame` with the columns of `.crd_items_cols`, one row per
#'   (document, item).
#' @noRd
.crd_items_of <- function(src) {
  out <- data.frame(origin_id = .crd_origin_id(src$src_path),
                    item_key = as.character(src$item_key),
                    library = as.character(src$library),
                    attachment_key = as.character(src$attachment_key),
                    item_version = as.integer(src$item_version),
                    item_modified = as.character(src$item_modified))
  out <- out[!duplicated(paste(out$origin_id, out$item_key, out$library, sep = "\r")), , drop = FALSE]
  rownames(out) <- NULL
  out
}

# The columns of `cred_pages`.
.crd_pages_cols <- c(origin_id = "VARCHAR NOT NULL", page = "INTEGER NOT NULL", start = "INTEGER")

#' Read and write where each stored document's PDF pages start
#'
#' `cred_pages` holds, by [.crd_origin_id()], one row per PDF page of each
#' stored document read from a PDF: the page number and the character
#' position in the document's stored text where it starts, `NULL` for a page
#' that could not be located ([.crd_page_starts()]). [crd_search()] reads it
#' for `page` and `page_end` (#56).
#'
#' @param con A DBI connection to the store, writable for the write.
#' @param pages `data.frame` with `origin_id`, `page`, `start`. A write
#'   replaces the whole record.
#' @return `.crd_pages_read()`: a `data.frame`, or `NULL` for a store with no
#'   record.
#' @noRd
.crd_pages_read <- function(con) {
  if (!DBI::dbExistsTable(con, "cred_pages")) return(NULL)
  DBI::dbGetQuery(con, "SELECT origin_id, page, start FROM cred_pages ORDER BY origin_id, page")
}

#' @rdname .crd_pages_read
#' @noRd
.crd_pages_write <- function(con, pages) {
  pages <- data.frame(origin_id = as.character(pages$origin_id), page = as.integer(pages$page),
                      start = as.integer(pages$start))
  if (anyNA(pages$origin_id) || anyNA(pages$page)) {
    stop("The page record needs an origin and a page number on every row.", call. = FALSE)
  }
  if (anyDuplicated(pages[c("origin_id", "page")])) {
    stop("The page record holds each page of a document once.", call. = FALSE)
  }
  ddl <- paste(names(.crd_pages_cols), unname(.crd_pages_cols), collapse = ", ")
  DBI::dbWithTransaction(con, {
    DBI::dbExecute(con, paste0("CREATE OR REPLACE TABLE cred_pages (", ddl, ")"))
    if (nrow(pages) > 0L) DBI::dbAppendTable(con, "cred_pages", pages)
  })
  invisible(pages)
}

#' The page record of an ingest's pages
#' @param pages The `pages` of [.crd_store_ingest()].
#' @noRd
.crd_pages_of <- function(pages) {
  out <- data.frame(origin_id = .crd_origin_id(pages$origin), page = as.integer(pages$page),
                    start = as.integer(pages$start))
  out[!duplicated(out[c("origin_id", "page")]), , drop = FALSE]
}

#' Rows of two item records as comparable strings
#' @noRd
.crd_items_rows <- function(x) {
  do.call(paste, c(lapply(x[names(.crd_items_cols)], as.character), sep = "\r"))
}

#' Read and write which ragnar last built or updated a store
#'
#' A store does not record the ragnar that wrote it, and a manifest value taken
#' from the pushing session describes the pusher, not the store. So
#' [crd_store_build()] and [crd_store_update()] stamp the session's ragnar into
#' the store's own one-row `cred_ragnar` table each time they write it, and
#' [crd_store_push()] reads the stamp back (#43).
#'
#' @param con A DBI connection to the store, writable for the write.
#' @return `.crd_ragnar_stamp_read()`: `character(1)`, `NA` for a store with no
#'   stamp. `.crd_ragnar_stamp_write()`: the version written, invisibly.
#' @noRd
.crd_ragnar_stamp_read <- function(con) {
  if (!DBI::dbExistsTable(con, "cred_ragnar")) return(NA_character_)
  v <- DBI::dbGetQuery(con, "SELECT ragnar_version FROM cred_ragnar")$ragnar_version
  if (length(v) != 1L || is.na(v)) return(NA_character_)
  as.character(v)
}

#' @rdname .crd_ragnar_stamp_read
#' @noRd
.crd_ragnar_stamp_write <- function(con) {
  v <- as.character(.crd_ragnar_version())
  DBI::dbWithTransaction(con, {
    DBI::dbExecute(con, "CREATE OR REPLACE TABLE cred_ragnar (ragnar_version VARCHAR NOT NULL)")
    DBI::dbExecute(con, "INSERT INTO cred_ragnar VALUES (?)", params = list(v))
  })
  invisible(v)
}

#' The ragnar this session has, or `NA` where none is installed
#'
#' For [.crd_store_describe()]'s fallback: a push needs only DBI and duckdb.
#' @return `character(1)`.
#' @noRd
.crd_ragnar_session_version <- function() {
  if (!requireNamespace("ragnar", quietly = TRUE)) return(NA_character_)
  as.character(.crd_ragnar_version())
}

#' Which ragnar schema a store is in
#'
#' ragnar 0.4.0 added `last_modified`, `content_hash` and `ingested_at` to
#' `documents`, and upgrades an older store to them on a read-write connect
#' (`research/ragnar-versions.md`). Read from the file, so it describes the
#' store whatever ragnar is installed.
#'
#' @param con A DBI connection to the store.
#' @return `"0.4.0"`, `"pre-0.4.0"`, or `NA` for a file with no `documents`.
#' @noRd
.crd_store_schema <- function(con) {
  if (!DBI::dbExistsTable(con, "documents")) return(NA_character_)
  if ("content_hash" %in% DBI::dbListFields(con, "documents")) "0.4.0" else "pre-0.4.0"
}

#' Resolve a build's or an update's sources, and say what is left out
#'
#' Says what the store will not hold, and which items it holds several files
#' for, before an ingest that can take hours.
#'
#' @inheritParams crd_store_build
#' @return A [tibble][tibble::tibble] (`citation_key`, `src_path`, and the
#'   identity columns of [.crd_zot_pdf_sources()]), one row per resolved PDF,
#'   whether or not the file is on this machine. Errors when nothing resolved.
#' @noRd
.crd_store_sources <- function(collection, citation_keys, zotero_dir, library) {
  resolved <- if (!is.null(collection)) {
    chk::chk_string(collection)
    .crd_zot_collection_pdfs(collection, zotero_dir = zotero_dir, library = library)
  } else {
    chk::chk_character(citation_keys)
    .crd_zot_key_pdfs(citation_keys, zotero_dir = zotero_dir, library = library)
  }
  src <- resolved$sources

  out <- resolved$left_out
  if (nrow(out) > 0L) {
    who <- ifelse(is.na(out$citation_key), paste0(out$item, " ", out$title), out$citation_key)
    message("Leaving out ", nrow(out), " item(s):\n",
            paste0("  ", who, ": ", out$reason, collapse = "\n"))
  }
  n_files <- table(src$citation_key)
  if (any(n_files > 1L)) {
    several <- n_files[n_files > 1L]
    message("Taking several PDFs for ", length(several), " item(s): ",
            paste0(names(several), " (", several, ")", collapse = ", "))
  }
  if (nrow(src) == 0L) stop("No PDF attachments resolved to ingest.", call. = FALSE)
  src
}

#' Name a document by every citation key it answers to
#'
#' One file can sit under two keys (the same PDF cited twice), and is ingested
#' once, so name every key it answers to.
#'
#' @param path `character` document paths.
#' @param src As returned by [.crd_store_sources()].
#' @return `character`, parallel to `path`: `key1/key2 (file.pdf)`.
#' @noRd
.crd_store_who <- function(path, src) {
  keys <- vapply(path, function(p) paste(src$citation_key[src$src_path == p], collapse = "/"),
                 character(1L), USE.NAMES = FALSE)
  paste0(keys, " (", basename(path), ")")
}

#' The skipped documents of an ingest, one line each, or `NULL`
#' @param ing As returned by [.crd_store_ingest()].
#' @param src As returned by [.crd_store_sources()].
#' @noRd
.crd_store_skipped <- function(ing, src) {
  if (nrow(ing$skipped) == 0L) return(NULL)
  paste0("  ", .crd_store_who(ing$skipped$origin, src), ": ", ing$skipped$reason, collapse = "\n")
}

#' Report what an ingest read differently, split, dropped or skipped
#'
#' @param ing As returned by [.crd_store_ingest()].
#' @param src As returned by [.crd_store_sources()].
#' @return `NULL`, invisibly. Messages, and a warning for skipped documents.
#' @noRd
.crd_store_report <- function(ing, src) {
  who <- function(path) .crd_store_who(path, src)
  notes <- ing$notes
  pdftools_read <- notes[notes$kind == "read_pdftools", , drop = FALSE]
  if (nrow(pdftools_read) > 0L) {
    message("Read with pdftools, because markitdown could not:\n",
            paste0("  ", who(pdftools_read$origin), ": ", pdftools_read$detail, collapse = "\n"))
    if (length(ing$ingested) > 1L && all(ing$ingested %in% pdftools_read$origin)) {
      message("  Every PDF was. That is markitdown failing on this machine rather than in ",
              "the PDFs:\n  ragnar::read_as_markdown() on one of them shows why.")
    }
  }
  split <- notes[notes$kind == "chunk_split", , drop = FALSE]
  if (nrow(split) > 0L) {
    n_split <- table(split$origin)
    message("Split chunks the embedding model refused whole: ",
            paste0(who(names(n_split)), " (", n_split, ")", collapse = ", "))
  }
  dropped <- notes[notes$kind == "chunk_dropped", , drop = FALSE]
  if (nrow(dropped) > 0L) {
    message("Left out of the embeddings, refused even when split:\n",
            paste0("  ", who(dropped$origin), ": ", dropped$detail, collapse = "\n"))
  }
  skipped <- .crd_store_skipped(ing, src)
  if (!is.null(skipped)) {
    warning("Skipped ", nrow(ing$skipped), " PDF(s):\n", skipped, call. = FALSE)
  }
  invisible(NULL)
}

#' Build a ragnar evidence store from Zotero PDFs
#'
#' Ingests the PDFs attached to a Zotero collection — or to an explicit set of
#' citation keys — into a ragnar DuckDB store, chunked, embedded and indexed
#' for both semantic and BM25 retrieval.
#'
#' The embedding model is pinned explicitly on every build. This matters more
#' than it looks: [ragnar::embed_ollama()] defaults to `embeddinggemma`, so a
#' store built without pinning is silently incomparable with every other store
#' in the shared corpus while appearing entirely healthy.
#'
#' Building is expensive and machine-local. Sharing a built store is done out
#' of band; see [crd_store_connect()] for the retrieval side.
#'
#' **What is ingested.** Every live PDF of each item: an appendix, or the other
#' parts of a multi-part report, are searchable too, and each still answers to
#' its item's citation key. Byte-identical copies on one item are ingested
#' once. Trashed items, trashed attachments and trashed collections are never
#' used. Before ingesting, the build lists every item it leaves out and why
#' (trashed, a note, a standalone attachment, no citation key, a citation key
#' shared by several items, no live PDF; for `citation_keys`, also not found
#' or unresolved), and the items it takes several PDFs from.
#'
#' **Which library.** Citation keys and collection names are unique within a
#' Zotero library at best, so both resolve in `library`. A key found in more
#' than one library, on two live items in one, or only in a library other than
#' `library`, is left out with a warning. A collection name that matches
#' more than one collection is an error listing each, with its `parent/child`
#' path. A collection's subcollections are not included.
#'
#' **What cannot be read or embedded.** One PDF that cannot be read or
#' embedded does not cost the build. A PDF that markitdown cannot read, such as one whose text carries a NUL byte, is
#' read with [pdftools::pdf_text()] instead, without markdown headings. A PDF
#' neither can read is skipped, and a warning names it and why. A chunk the
#' embedding model refuses whole, such as a long run of figure glyphs, is
#' split until each part embeds; a part still refused at 64 characters is
#' left out of the embeddings. Both are reported. A failure of the embedding
#' service itself still stops the build and leaves no store: it would cost
#' every PDF still to come, silently, rather than one that is named.
#'
#' The build says what it will ingest before it starts, and what it
#' ingested, read differently, split or skipped when it ends. In between,
#' ragnar reports each file as it is ingested when `progress = TRUE`, which is
#' the default in an interactive session. Each line names the file's full
#' local path, so a script that keeps its output as a log leaves it off.
#'
#' @param store_path `character(1)` path for the `.duckdb` store to create.
#' @param collection `character(1)` Zotero collection name, or a
#'   `parent/child` path when the name alone matches more than one. Supply
#'   exactly one of `collection` or `citation_keys`.
#' @param citation_keys `character` vector of Better BibTeX citation keys.
#' @param model `character(1)` Ollama embedding model.
#'   Default `"nomic-embed-text"` — the model the shared stores are built with.
#' @param zotero_dir `character(1)` Zotero data directory. Default `"~/Zotero"`.
#' @param overwrite `logical(1)` replace an existing store. Default `FALSE`.
#'   To add, replace or drop a few documents, [crd_store_update()] changes
#'   only those.
#' @param progress `logical(1)` show ragnar's per-file progress while
#'   ingesting. Default [rlang::is_interactive()]. Each line names a file's
#'   full local path.
#' @inheritParams crd_zot_src_lookup
#' @return Invisibly, a [tibble][tibble::tibble] with one row per ingested
#'   file (`citation_key`, `src_path`), so a key with several PDFs has several
#'   rows; a skipped PDF has none. Prints document and chunk counts.
#' @seealso [crd_store_update()] to bring a built store up to date.
#' @export
#' @examples
#' \dontrun{
#' crd_store_build("data/rag/vca_refs.duckdb", collection = "vca",
#'                 library = "NewGraphEnvironment")
#'
#' crd_store_build(
#'   "data/rag/adhoc.duckdb",
#'   citation_keys = c("hall_etal2007Predictingriver", "beechie_etal2005ClassificationHabitat")
#' )
#' }
crd_store_build <- function(store_path,
                            collection = NULL,
                            citation_keys = NULL,
                            model = "nomic-embed-text",
                            zotero_dir = "~/Zotero",
                            overwrite = FALSE,
                            library = getOption("cred.zotero_library"),
                            progress = rlang::is_interactive()) {
  chk::chk_string(store_path)
  chk::chk_string(model)
  chk::chk_flag(overwrite)
  chk::chk_flag(progress)

  # Cheap argument validation before the dependency check, so a caller who got
  # the arguments wrong is told that rather than being sent to install DuckDB.
  if (is.null(collection) == is.null(citation_keys)) {
    stop("Supply exactly one of `collection` or `citation_keys`.", call. = FALSE)
  }
  .crd_need(c("ragnar", "DBI", "duckdb"))
  if (file.exists(store_path) && !overwrite) {
    stop("Store already exists: ", store_path, "\n  Pass overwrite = TRUE to rebuild.",
         call. = FALSE)
  }

  src <- .crd_store_sources(collection, citation_keys, zotero_dir, library)

  exists_flag <- file.exists(src$src_path)
  if (any(!exists_flag)) {
    warning("Skipping ", sum(!exists_flag), " missing file(s): ",
            paste(src$citation_key[!exists_flag], collapse = ", "), call. = FALSE)
    src <- src[exists_flag, ]
  }
  if (nrow(src) == 0L) stop("No source PDFs available to ingest.", call. = FALSE)

  .crd_ollama_check(model)

  dir.create(dirname(store_path), recursive = TRUE, showWarnings = FALSE)
  store <- ragnar::ragnar_store_create(
    location = store_path,
    embed = function(x) ragnar::embed_ollama(x, model = model),
    overwrite = overwrite
  )

  # Ingest is the long call that fails — Ollama dying part way through, an
  # interrupt. (An unreadable PDF or a refused chunk no longer does: those cost
  # one document or one chunk, and are named; see .crd_ingest_prepare().) A
  # half-ingested store left on disk is worse than none: the retry is refused
  # as "already exists", and the short store answers queries from a fraction of
  # the corpus without saying so.
  complete <- FALSE
  on.exit({
    try(DBI::dbDisconnect(store@con, shutdown = TRUE), silent = TRUE)
    if (!complete) unlink(store_path)
  }, add = TRUE)

  # Before the ingest, so a file that changes while it is read is recorded by
  # its old bytes, and the next update reads it again rather than never.
  md5 <- tools::md5sum(unique(src$src_path))
  message("Ingesting ", nrow(src), " PDF(s) into ", store_path)
  ing <- .crd_store_ingest(store, src$src_path, progress = progress)
  if (length(ing$ingested) == 0L) {
    stop("No PDF could be ingested:\n", .crd_store_skipped(ing, src), call. = FALSE)
  }

  # The store is complete the moment ingest returns with a document in it.
  # Anything after this point only produces a progress message, and must never
  # be able to delete an embedding run that can take hours.
  complete <- TRUE

  # Without a record a later update cannot see a changed file, but the store
  # itself is sound, so a failed write costs the record, never the store.
  tryCatch(
    .crd_sources_write(store@con, .crd_origin_id(ing$ingested), unname(md5[ing$ingested])),
    error = function(e) {
      warning("Could not record the ingested files' md5 in the store: ", conditionMessage(e),
              "\n  crd_store_update() will treat this store as one built before records.",
              call. = FALSE)
    }
  )
  tryCatch(
    .crd_items_write(store@con, .crd_items_of(src[src$src_path %in% ing$ingested, , drop = FALSE])),
    error = function(e) {
      warning("Could not record the Zotero item of each document in the store: ",
              conditionMessage(e), "\n  crd_search() will not name items, and crd_store_check() ",
              "will report every document as not recorded, until a rebuild.", call. = FALSE)
    }
  )
  tryCatch(
    .crd_pages_write(store@con, .crd_pages_of(ing$pages)),
    error = function(e) {
      warning("Could not record where each document's pages start in the store: ",
              conditionMessage(e), "\n  crd_search() will return no page until a rebuild.",
              call. = FALSE)
    }
  )
  tryCatch(
    .crd_ragnar_stamp_write(store@con),
    error = function(e) {
      warning("Could not record the ragnar version in the store: ", conditionMessage(e),
              "\n  crd_store_push() will record this session's ragnar instead, and say so.",
              call. = FALSE)
    }
  )

  .crd_store_report(ing, src)

  count_rows <- function(table) {
    tryCatch(DBI::dbGetQuery(store@con, paste0("SELECT COUNT(*) AS n FROM ", table))$n,
             error = function(e) NA_integer_)
  }
  n_docs <- count_rows("documents")
  n_chunks <- count_rows("chunks")

  message("Store built: ", store_path, " | docs: ", n_docs, " | chunks: ", n_chunks,
          " | model: ", model)
  invisible(src[src$src_path %in% ing$ingested, c("citation_key", "src_path"), drop = FALSE])
}

#' Bring an existing evidence store up to date with Zotero
#'
#' Resolves sources exactly as [crd_store_build()] does, then changes only
#' what differs: PDFs new to the store are ingested, PDFs whose bytes changed
#' are ingested again, and documents whose source no longer resolves (an item
#' trashed, an attachment replaced, a member taken out of the collection) are
#' removed. Everything else is kept as it is, without being read or embedded
#' again. The result holds the documents a fresh build from the same arguments
#' would hold, at the cost of the changes alone.
#'
#' **What it records of each document.** The Zotero item it belongs to (see
#' [crd_store_check()]) and where its PDF pages start (see [crd_search()]). A
#' newly read document takes its item as it is now; a kept one keeps the
#' version and modification time its item had when it was read, so
#' [crd_store_check()] can say the item changed since, where a fresh build
#' would record it as it is now. A kept document of a store built before cred
#' recorded items has its item recorded as it is now, and the update says so; one
#' built before cred recorded pages has none until it is read again.
#'
#' **How a document is matched.** A store records each document by the path
#' its PDF had on the machine that built it. A file Zotero holds is matched by
#' its `storage/<attachment key>/<file name>` instead, so a store built on a
#' machine whose Zotero data directory is elsewhere updates cleanly. A linked
#' file is matched by its whole path, so it is read again on a machine where
#' it lies elsewhere, and so is an attachment whose file Zotero renamed.
#'
#' **How a changed file is seen.** [crd_store_build()] and this function
#' record each ingested file's md5 in the store. A stored file with no record,
#' as in every store built before stores carried one, is recorded as it is now, and
#' the update says so, because a change made to it before then cannot be
#' seen. A changed file that can no longer be read loses its document, as a
#' build would leave it out, and is tried again by the next update.
#'
#' **What is kept that a build would leave out.** A PDF that resolves in
#' Zotero but cannot be read on this machine, because it is not there or not
#' readable, keeps its stored document, and is named.
#' A partly synced Zotero `storage/` directory would otherwise strip the store
#' of every file it has not downloaded.
#'
#' **What it embeds with.** The store's own recorded embedder, which is the
#' one [crd_store_build()] pinned, so there is no `model` argument. Before
#' anything is ingested that embedder is probed: an embedding service that
#' does not answer, or a model that now returns a different width than the
#' store holds, stops the update.
#'
#' **What a failure costs.** The update works on a copy beside the store and
#' replaces the store with it only when it has finished. An update that stops
#' part way, for whatever reason, leaves the store exactly as it was, and so
#' does one that would leave it with no documents. When the update would
#' ingest nothing, drop nothing and record nothing new, the store is not
#' written at all, so a new PDF that cannot be read does not rewrite it.
#' Close any connection to the store before updating it.
#'
#' **How big the result is.** The updated copy is written out again into a
#' fresh file, holding only its live rows, and the search indexes are built
#' once on that file, so the store comes out the size a fresh
#' [crd_store_build()] of the same documents would be. An update that
#' changes nothing leaves a store as it was, whatever free space it holds.
#' While it runs, up to three files sit beside each other: the store, the
#' working copy (larger than the store when ragnar upgrades it, below), and
#' the compacted file, about the size of the result.
#'
#' **A store written before ragnar 0.4.0.** An update that changes it also
#' upgrades it to the schema ragnar 0.4.0 writes, because ragnar upgrades a
#' store as it opens it for writing: `documents` gains three columns. The
#' space the upgrade frees in the working copy does not reach the store, and
#' the indexes are built afresh, so search works as on a fresh build. An update that changes nothing leaves
#' the store, and its schema, as they were. Once upgraded, a store cannot be
#' ingested into by ragnar 0.3.x, so anyone sharing it needs cred and ragnar
#' current.
#'
#' **After an update.** The store's md5 no longer matches the manifest, so
#' [crd_store_connect()] would replace it with the copy the manifest
#' describes. Push it with [crd_store_push()], or open it with
#' `crd_store_connect(verify = FALSE)` until then.
#'
#' @param store_path `character(1)` path to an existing `.duckdb` store.
#' @inheritParams crd_store_build
#' @return Invisibly, a [tibble][tibble::tibble] with one row per resolved
#'   file the store now holds (`citation_key`, `src_path`), as
#'   [crd_store_build()] returns. Prints how many documents were added,
#'   replaced, removed and kept.
#' @seealso [crd_store_build()] to build a store from scratch.
#' @export
#' @examples
#' \dontrun{
#' crd_store_build("data/rag/vca_refs.duckdb", collection = "vca",
#'                 library = "NewGraphEnvironment")
#' # ... a paper is added to the collection in Zotero, another is trashed ...
#' crd_store_update("data/rag/vca_refs.duckdb", collection = "vca",
#'                  library = "NewGraphEnvironment")
#' }
crd_store_update <- function(store_path,
                             collection = NULL,
                             citation_keys = NULL,
                             zotero_dir = "~/Zotero",
                             library = getOption("cred.zotero_library"),
                             progress = rlang::is_interactive()) {
  chk::chk_string(store_path)
  chk::chk_flag(progress)
  if (is.null(collection) == is.null(citation_keys)) {
    stop("Supply exactly one of `collection` or `citation_keys`.", call. = FALSE)
  }
  .crd_need(c("ragnar", "DBI", "duckdb"))
  if (!file.exists(store_path)) {
    stop("No store at ", store_path, "\n  crd_store_build() creates one.", call. = FALSE)
  }
  # A copy of the database file alone would leave the log's transactions out.
  if (file.exists(paste0(store_path, ".wal"))) {
    stop("The store has a write-ahead log beside it (", basename(store_path), ".wal): a ",
         "process has it open, or one that had it open for writing stopped without closing it.\n",
         "  Close the process that has it open and retry. If none does, opening it for writing ",
         "once and closing it replays the log:\n",
         "    DBI::dbDisconnect(DBI::dbConnect(duckdb::duckdb(), \"", store_path, "\"), shutdown = TRUE)",
         call. = FALSE)
  }
  leftover <- Sys.glob(paste0(store_path, ".updating-*"))
  if (length(leftover) > 0L) {
    warning("Copies of the store left by an update that did not finish:\n",
            paste0("  ", leftover, collapse = "\n"), call. = FALSE)
  }

  src <- .crd_store_sources(collection, citation_keys, zotero_dir, library)
  paths <- unique(src$src_path)
  ids <- .crd_origin_id(paths)
  md5 <- rep(NA_character_, length(paths))
  exists <- file.exists(paths)
  md5[exists] <- unname(tools::md5sum(paths[exists]))
  # A file is here when it can be read, not when it exists: md5sum() answers NA
  # for one without read permission, and that NA would reach ragnar as a path.
  here <- !is.na(md5)

  # Everything that can refuse runs against the original, read-only, before
  # anything is copied.
  store <- ragnar::ragnar_store_connect(store_path, read_only = TRUE)
  on.exit(if (!is.null(store)) try(DBI::dbDisconnect(store@con, shutdown = TRUE), silent = TRUE),
          add = TRUE)
  docs <- DBI::dbGetQuery(store@con, "SELECT doc_id, origin FROM documents")
  rec <- .crd_sources_read(store@con)
  old_items <- .crd_items_read(store@con)
  old_pages <- .crd_pages_read(store@con)
  docs$id <- .crd_origin_id(docs$origin)
  stored <- ids %in% docs$id

  # Per document, not per store: an entry missing from the record is a file
  # whose stored text cannot be vouched for, whether or not the table exists.
  was <- if (is.null(rec)) rep(NA_character_, length(ids)) else rec$md5[match(ids, rec$origin_id)]
  unrecorded <- here & stored & is.na(was)
  added <- here & !stored
  replaced <- here & stored & !is.na(was) & md5 != was
  removed <- !docs$id %in% ids
  to_ingest <- paths[added | replaced]

  if (length(to_ingest) > 0L) {
    probe <- tryCatch(store@embed("cred update probe"), error = function(e) e)
    if (inherits(probe, "condition")) {
      stop("The store's embedder could not embed, so nothing can be added:\n  ",
           .crd_indent_cause(conditionMessage(probe)), "\n",
           .crd_embed_remedy(.crd_retrieval_failure(probe), probe, store = store,
                             context = "update"),
           call. = FALSE)
    }
    # The width compared here, from the one probe, rather than through
    # .crd_check_store_embedding(): that probes again, and if the second probe
    # failed it would warn in connect's words, let the update carry on, and
    # spend connect's once-per-session warning for this store. Its advice is
    # connect's too: an argument this function does not have, a manifest it
    # never read.
    meta <- .crd_store_meta_brief(store)
    got <- .crd_embed_width(probe)
    if (.crd_have(meta$size) && .crd_have(got) && !identical(got, as.integer(meta$size))) {
      rlang::abort(
        paste0(
          "Embedding width mismatch for '", basename(store_path), "', so nothing can be added.\n",
          "  this store holds:                  ", meta$size, "-wide embeddings\n",
          "  its recorded embedder now returns: ", got, "-wide\n",
          "  The model that name resolves to on this machine is no longer the one the\n",
          "  store was built with, and adding to it would mix the two.\n",
          "    ollama pull ", .crd_fallback_model(store = store), "\n",
          "  or rebuild with crd_store_build()."
        ),
        class = c("cred_store_embedding_mismatch", "cred_store_embedding_check"),
        store_size = as.integer(meta$size), embed_width = got, store_model = meta$model
      )
    }
  }
  DBI::dbDisconnect(store@con, shutdown = TRUE)
  store <- NULL

  if (any(!here & !stored)) {
    warning("Skipping ", sum(!here & !stored), " missing or unreadable file(s): ",
            paste(.crd_store_who(paths[!here & !stored], src), collapse = ", "), call. = FALSE)
  }
  if (any(!here & stored)) {
    message("Keeping ", sum(!here & stored), " stored document(s) whose file cannot be read ",
            "on this machine:\n", paste0("  ", .crd_store_who(paths[!here & stored], src),
                                         collapse = "\n"))
  }

  # The record the store should end with: the md5 of every file kept or
  # ingested, and the old entry for a stored file this machine cannot read. A
  # replaced file that could not be ingested has neither, so the next update
  # reads it again.
  new_rec <- function(ingested) {
    take <- (here & stored & !replaced) | paths %in% ingested
    keep_old <- !here & stored & !is.na(was)
    data.frame(origin_id = c(ids[take], ids[keep_old]), md5 = c(md5[take], was[keep_old]))
  }
  same_rec <- function(x) {
    !is.null(rec) && setequal(paste(rec$origin_id, rec$md5), paste(x$origin_id, x$md5))
  }
  # The item record the store should end with: one row per (document, parent)
  # for every document it holds. A newly read document takes its parent as
  # it is now; a kept one keeps the version and modification time it was read
  # at, for every parent it still has, and a parent the record lacks (an older
  # store, or an attachment moved to another item) is taken as it is now and
  # counted in "unrecorded".
  new_items <- function(ingested) {
    held <- (stored & !replaced) | paths %in% ingested
    out <- .crd_items_of(src[src$src_path %in% paths[held], , drop = FALSE])
    fresh <- out$origin_id %in% .crd_origin_id(ingested)
    m <- rep(NA_integer_, nrow(out))
    if (!is.null(old_items)) {
      key <- function(x) paste(x$origin_id, x$item_key, x$library, sep = "\r")
      m <- match(key(out), key(old_items))
      keep <- !fresh & !is.na(m)
      out$item_version[keep] <- old_items$item_version[m[keep]]
      out$item_modified[keep] <- old_items$item_modified[m[keep]]
    }
    attr(out, "unrecorded") <- sum(!fresh & is.na(m))
    out
  }
  same_items <- function(x) {
    !is.null(old_items) && setequal(.crd_items_rows(old_items), .crd_items_rows(x))
  }
  # The resolved files the store holds once `gone` documents are dropped and
  # `ingested` files added.
  current <- function(ingested = character(), gone = integer()) {
    kept <- docs$id[!docs$doc_id %in% gone]
    held <- .crd_origin_id(src$src_path) %in% c(kept, .crd_origin_id(ingested))
    invisible(src[held, c("citation_key", "src_path"), drop = FALSE])
  }

  dropped <- docs$doc_id[removed | docs$id %in% ids[replaced]]
  kept_items <- new_items(character())
  if (length(to_ingest) == 0L && length(dropped) == 0L && same_rec(new_rec(character())) &&
      same_items(kept_items)) {
    message("Store is current: ", store_path, " | kept: ", nrow(docs))
    return(current())
  }
  if (any(unrecorded)) {
    message("Recording the md5 of ", sum(unrecorded), " stored file(s) the store has no ",
            "record for, as they are now.\n  A change made to one of them before this ",
            "update cannot be seen; rebuild with crd_store_build() to be sure of them.")
  }
  if (attr(kept_items, "unrecorded") > 0L) {
    message("Recording the Zotero item of ", attr(kept_items, "unrecorded"), " stored ",
            "document(s) the store has no record of, as the item is now.\n  crd_store_check() ",
            "cannot see a change made to one of those items before this update.")
  }

  # The work is done on a copy, and the copy replaces the store only once it
  # is finished: ragnar commits each document on its own and builds the index
  # once at the end, so a store updated in place and interrupted would be left
  # with an index that does not match its documents.
  #
  # The copy is then compacted into a second file, which is what replaces the
  # store (#48). Rebuilding an index drops the old one, and duckdb keeps the
  # space it held: updated stores carried 32 to 76 % free blocks. So the
  # working copy loses its indexes before anything is written to it, and they
  # are built once, on the compacted file.
  work <- paste0(store_path, ".updating-", Sys.getpid())
  compact <- paste0(work, "-compact")
  on.exit(unlink(c(work, paste0(work, ".wal"), compact, paste0(compact, ".wal"))), add = TRUE)
  if (!file.copy(store_path, work, overwrite = TRUE)) {
    stop("Could not copy the store to ", work, call. = FALSE)
  }
  # Before ragnar opens it: ragnar 0.4.0 upgrades a pre-0.4.0 store as it opens
  # it for writing, and the upgrade recreates every index it finds.
  .crd_store_drop_indexes(work)
  store <- ragnar::ragnar_store_connect(work, read_only = FALSE)

  # A replaced document goes before its file is read again, as a removed one
  # does, so ragnar is only ever handed origins it does not hold: a path it
  # holds would be updated in place or skipped by ragnar's rules, not cred's,
  # and a skipped replacement would leave the old text standing.
  #
  # Two statements, not one transaction: in a store written before ragnar
  # 0.4.0 `embeddings` holds a foreign key on `documents`, and duckdb checks it
  # against rows as they were when the transaction began, so a document cannot
  # go in the transaction that deleted its embeddings. ragnar 0.4.0 drops the
  # key as it opens the copy, so one transaction would work today; two
  # statements are correct under either schema. The copy is what makes the
  # update all-or-nothing.
  if (length(dropped) > 0L) {
    DBI::dbExecute(store@con, "DELETE FROM embeddings WHERE doc_id = ?", params = list(dropped))
    DBI::dbExecute(store@con, "DELETE FROM documents WHERE doc_id = ?", params = list(dropped))
  }

  ing <- list(ingested = character(), skipped = tibble::tibble(origin = character(), reason = character()),
              notes = tibble::tibble(origin = character(), kind = character(), detail = character()),
              pages = tibble::tibble(origin = character(), page = integer(), start = integer()))
  if (length(to_ingest) > 0L) {
    message("Ingesting ", length(to_ingest), " PDF(s) into ", store_path)
    # No index here: it is built on the compacted file.
    ing <- .crd_store_ingest(store, to_ingest, progress = progress, build_index = FALSE)
  }

  final <- new_rec(ing$ingested)
  final_items <- new_items(ing$ingested)
  n_docs <- DBI::dbGetQuery(store@con, "SELECT COUNT(*) AS n FROM documents")$n
  if (n_docs == 0L) {
    stop("This update would leave the store with no documents, so the store is unchanged.",
         if (nrow(ing$skipped) > 0L) paste0("\n", .crd_store_skipped(ing, src)), call. = FALSE)
  }
  if (length(ing$ingested) == 0L && length(dropped) == 0L && same_rec(final) &&
      same_items(final_items)) {
    # Nothing could be ingested and nothing else changed: the copy differs
    # from the store only by its dropped indexes, and replacing the store with
    # a rebuilt one would change its md5 for nothing.
    .crd_store_report(ing, src)
    message("Store is current: ", store_path, " | kept: ", nrow(docs))
    return(current())
  }
  .crd_sources_write(store@con, final$origin_id, final$md5)
  .crd_items_write(store@con, final_items)
  # The pages of every kept document as recorded, and of each newly read one.
  kept_ids <- docs$id[!docs$doc_id %in% dropped]
  kept_pages <- if (is.null(old_pages)) NULL else old_pages[old_pages$origin_id %in% kept_ids, , drop = FALSE]
  .crd_pages_write(store@con, rbind(kept_pages, .crd_pages_of(ing$pages)))
  .crd_ragnar_stamp_write(store@con)

  n_chunks <- DBI::dbGetQuery(store@con, "SELECT COUNT(*) AS n FROM chunks")$n
  # duckdb closes a database, and checkpoints it, only when its last
  # connection goes; a log left beside the copy would be lost in the rename.
  DBI::dbExecute(store@con, "CHECKPOINT")
  DBI::dbDisconnect(store@con, shutdown = TRUE)
  store <- NULL
  if (file.exists(paste0(work, ".wal"))) {
    stop("The updated copy kept a write-ahead log after closing; the store is unchanged.",
         call. = FALSE)
  }
  # Every kept copy leaves with indexes built by ragnar's own statements, with
  # their metrics, whichever duckdb runs: a copy that carried them would
  # replay the SQL duckdb recorded, which before duckdb 2.0 has no metric (#43).
  .crd_store_compact(work, compact)
  unlink(work)
  if (file.exists(paste0(compact, ".wal")) || !file.rename(compact, store_path)) {
    stop("Could not move the updated store into place at ", store_path,
         "; the store is unchanged.", call. = FALSE)
  }

  .crd_store_report(ing, src)
  ok <- paths %in% ing$ingested
  n_removed <- sum(removed) + sum(docs$id %in% ids[replaced & !ok])
  message("Store updated: ", store_path, " | added: ", sum(added & ok),
          " | replaced: ", sum(replaced & ok), " | removed: ", n_removed,
          " | kept: ", nrow(docs) - length(dropped), " | docs: ", n_docs, " | chunks: ", n_chunks,
          "\n  Its md5 has changed: push it with crd_store_push(), or open it with ",
          "crd_store_connect(verify = FALSE) until then, which would otherwise replace it ",
          "with the copy the manifest describes. Reconnect any session that had it open.")
  current(ing$ingested, dropped)
}

#' Check each stored document against the Zotero item it came from
#'
#' A store records, for each document, the Zotero item it belongs to: the
#' parent item's key and library, the attachment, and the item's version and
#' modification time when the document was read ([crd_store_build()] and
#' [crd_store_update()] write the record). This compares that record with
#' Zotero as it is now, so a document whose item has gone, or changed since,
#' is found rather than quietly joining nothing.
#'
#' The store is opened read-only, and Zotero's database is read as
#' [crd_zot_src_lookup()] reads it. Only DBI and duckdb are needed, not
#' ragnar or Ollama.
#'
#' @param store a store: the path to a `.duckdb` file, or a store from
#'   [crd_store_connect()].
#' @inheritParams crd_zot_src_lookup
#' @return A [tibble][tibble::tibble], one row per document and item (a file
#'   that sits under two items has two), in `origin` order:
#'   - `origin` (`character`) — the document's origin in the store.
#'   - `citation_key` (`character`) — the item's citation key now, `NA` where
#'     the item has none or is not found.
#'   - `item_key`, `library`, `attachment_key` (`character`) — as recorded.
#'     `library` is `"user"` for My Library, or a group's groupID.
#'   - `item_version`, `item_version_now` (`integer`) — Zotero's sync version
#'     of the item when the document was read, and now.
#'   - `item_modified`, `item_modified_now` (`character`) — its modification
#'     time (UTC) then and now. This moves with an edit not yet synced, which
#'     the version does not.
#'   - `status` (`character`):
#'     - `"ok"` — the item is live and unchanged.
#'     - `"changed"` — the item's version or modification time has moved:
#'       the item was edited since the document was read.
#'     - `"attachment_gone"` — the item is live, but the attachment the
#'       document was read from is no longer one of its live attachments:
#'       trashed, deleted, or moved to another item. A PDF replaced in Zotero
#'       reads this way, since the replacement is a new attachment.
#'     - `"trashed"` — the item is in the trash. Zotero moves the items
#'       merged into another to the trash.
#'     - `"missing"` — no item with that key in that library: deleted, or
#'       its trash emptied.
#'     - `"no_library"` — the recorded library is not in this Zotero (a group
#'       library this machine does not sync), so the item cannot be checked
#'       here.
#'     - `"not_recorded"` — the store has no record for the document (built
#'       before records existed); rebuild it to record one.
#' @seealso [crd_store_update()] to bring a store up to date with Zotero.
#' @export
#' @examples
#' \dontrun{
#' chk <- crd_store_check("data/rag/vca_refs.duckdb")
#' chk[chk$status != "ok", c("origin", "citation_key", "status")]
#' }
crd_store_check <- function(store, zotero_dir = "~/Zotero") {
  chk::chk_string(zotero_dir)
  if (is.character(store)) {
    chk::chk_string(store)
    .crd_need(c("DBI", "duckdb"))
    if (!file.exists(store)) stop("No store at ", store, call. = FALSE)
    con <- DBI::dbConnect(duckdb::duckdb(), store, read_only = TRUE)
    on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  } else {
    con <- tryCatch(store@con, error = function(e) NULL)
    if (!inherits(con, "DBIConnection")) {
      stop("`store` must be a path to a store, or a store from crd_store_connect().",
           call. = FALSE)
    }
  }

  origins <- DBI::dbGetQuery(con, "SELECT origin FROM documents ORDER BY origin")$origin
  ids <- .crd_origin_id(origins)
  rec <- .crd_items_read(con)
  if (is.null(rec)) rec <- .crd_items_empty()
  rec <- rec[rec$origin_id %in% ids, , drop = FALSE]
  # A document with no record gets one row of NA; every column is built at
  # full length, since data.frame() cannot recycle a scalar against none.
  bare <- origins[!ids %in% rec$origin_id]
  na_chr <- rep(NA_character_, length(bare))
  rows <- rbind(
    data.frame(origin = origins[match(rec$origin_id, ids)], rec[names(.crd_items_cols)]),
    data.frame(origin = bare, origin_id = .crd_origin_id(bare), item_key = na_chr,
               library = na_chr, attachment_key = na_chr,
               item_version = rep(NA_integer_, length(bare)), item_modified = na_chr)
  )
  rows <- rows[order(rows$origin, rows$item_key, method = "radix"), , drop = FALSE]

  zcon <- .crd_zot_connect(zotero_dir)
  on.exit(.crd_zot_disconnect(zcon), add = TRUE)
  keys <- unique(rows$item_key[!is.na(rows$item_key)])
  now <- if (length(keys) > 0L) {
    RSQLite::dbGetQuery(zcon, sprintf("
      SELECT i.key AS item_key, l.type AS type, g.groupID AS group_id,
             i.version AS item_version, i.dateModified AS item_modified,
             i.itemID IN (SELECT itemID FROM deletedItems) AS trashed,
             (SELECT CAST(v.value AS TEXT) FROM itemData d
                JOIN itemDataValues v ON v.valueID = d.valueID
                JOIN fields f ON f.fieldID = d.fieldID
               WHERE d.itemID = i.itemID AND f.fieldName = 'citationKey') AS citation_key
      FROM items i
      JOIN libraries l ON l.libraryID = i.libraryID
      LEFT JOIN groups g ON g.libraryID = i.libraryID
      WHERE i.key IN (%s)
    ", paste(rep("?", length(keys)), collapse = ", ")), params = as.list(keys))
  } else {
    data.frame(item_key = character(), type = character(), group_id = integer(),
               item_version = integer(), item_modified = character(), trashed = integer(),
               citation_key = character())
  }
  now$library <- .crd_zot_library_name(now$type, now$group_id)
  # A key is unique within a library, so (library, key) finds one item or none.
  hit <- match(paste(rows$library, rows$item_key, sep = "\r"),
               paste(now$library, now$item_key, sep = "\r"))
  hit[is.na(rows$item_key) | is.na(rows$library)] <- NA_integer_

  # The recorded attachment: still a live attachment of the same item?
  att_keys <- unique(rows$attachment_key[!is.na(rows$attachment_key)])
  att <- if (length(att_keys) > 0L) {
    RSQLite::dbGetQuery(zcon, sprintf("
      SELECT a.key AS attachment_key, p.key AS item_key, l.type AS type, g.groupID AS group_id
      FROM itemAttachments ia
      JOIN items a ON a.itemID = ia.itemID
      JOIN items p ON p.itemID = ia.parentItemID
      JOIN libraries l ON l.libraryID = a.libraryID
      LEFT JOIN groups g ON g.libraryID = a.libraryID
      WHERE a.key IN (%s)
      AND   a.itemID NOT IN (SELECT itemID FROM deletedItems)
    ", paste(rep("?", length(att_keys)), collapse = ", ")), params = as.list(att_keys))
  } else {
    data.frame(attachment_key = character(), item_key = character(), type = character(),
               group_id = integer())
  }
  att_live <- paste(rows$library, rows$item_key, rows$attachment_key, sep = "\r") %in%
    paste(.crd_zot_library_name(att$type, att$group_id), att$item_key, att$attachment_key,
          sep = "\r")

  libs <- .crd_zot_libraries(zcon)
  here <- rows$library %in% .crd_zot_library_name(libs$type, libs$group_id)
  v_now <- as.integer(now$item_version[hit])
  m_now <- as.character(now$item_modified[hit])
  status <- ifelse(is.na(rows$item_key), "not_recorded",
            ifelse(!here, "no_library",
            ifelse(is.na(hit), "missing",
            ifelse(now$trashed[hit] %in% 1L, "trashed",
            ifelse(!att_live, "attachment_gone",
            ifelse(paste(rows$item_version) != paste(v_now) |
                     paste(rows$item_modified) != paste(m_now), "changed", "ok"))))))
  rownames(rows) <- NULL
  tibble::tibble(
    origin = rows$origin,
    citation_key = as.character(now$citation_key[hit]),
    item_key = rows$item_key,
    library = rows$library,
    attachment_key = rows$attachment_key,
    item_version = as.integer(rows$item_version),
    item_version_now = v_now,
    item_modified = rows$item_modified,
    item_modified_now = m_now,
    status = status
  )
}

#' Drop a store's search indexes
#'
#' Removes the HNSW indexes on `embeddings` and every `fts_main_*` schema, on a
#' plain connection, so nothing ragnar does on opening the store recreates
#' them. Used on an update's working copy, whose indexes are built afresh on
#' the compacted file.
#'
#' @param path `character(1)` path to a store no connection has open.
#' @return `NULL`, invisibly.
#' @noRd
.crd_store_drop_indexes <- function(path) {
  con <- DBI::dbConnect(duckdb::duckdb(), path)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  DBI::dbExecute(con, "INSTALL vss; LOAD vss; SET hnsw_enable_experimental_persistence = true")
  idx <- DBI::dbGetQuery(con, "SELECT index_name FROM duckdb_indexes()
                               WHERE database_name = current_database() AND table_name = 'embeddings'")
  for (i in idx$index_name) {
    DBI::dbExecute(con, paste("DROP INDEX", DBI::dbQuoteIdentifier(con, i)))
  }
  fts <- DBI::dbGetQuery(con, "SELECT schema_name FROM duckdb_schemas()
                               WHERE database_name = current_database() AND schema_name LIKE 'fts_main_%'")
  for (f in fts$schema_name) {
    DBI::dbExecute(con, paste("DROP SCHEMA", DBI::dbQuoteIdentifier(con, f), "CASCADE"))
  }
  DBI::dbExecute(con, "CHECKPOINT")
  invisible(NULL)
}

#' Row counts of every table in an attached database
#'
#' @param con A duckdb connection with `db` attached.
#' @param db `character(1)` the attached database's name.
#' @return Named `numeric`, one count per `schema.table`, sorted by name.
#' @noRd
.crd_store_rows <- function(con, db) {
  tables <- DBI::dbGetQuery(con, "SELECT schema_name, table_name FROM duckdb_tables()
                                  WHERE database_name = ?", params = list(db))
  q <- function(x) DBI::dbQuoteIdentifier(con, x)
  n <- vapply(seq_len(nrow(tables)), function(i) {
    as.numeric(DBI::dbGetQuery(con, paste0("SELECT COUNT(*) AS n FROM ", q(db), ".",
                                           q(tables$schema_name[i]), ".",
                                           q(tables$table_name[i])))$n)
  }, numeric(1))
  names(n) <- paste(tables$schema_name, tables$table_name, sep = ".")
  n[order(names(n), method = "radix")]
}

#' Copy a store into a fresh file and build its indexes there
#'
#' duckdb reuses a free block but never gives one back, so a store whose
#' indexes were rebuilt carries the space the old ones held. `COPY FROM
#' DATABASE` writes only the live rows into a new file, and the indexes are
#' then built once, by ragnar, on that file: what a fresh build leaves (#48).
#' `from` should hold no indexes ([.crd_store_drop_indexes()]), or the copy
#' replays the SQL duckdb recorded for them, which before duckdb 2.0 has no
#' metric.
#'
#' @param from `character(1)` path to the store to copy; no connection may
#'   have it open.
#' @param to `character(1)` path of the new file; must not exist.
#' @return `to`, invisibly. Stops if a table's row count differs between the
#'   two, or if the new file is left with a write-ahead log.
#' @noRd
.crd_store_compact <- function(from, to) {
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(if (!is.null(con)) DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  # An in-memory database spills to `.tmp` under the working directory.
  spill <- tempfile("cred-compact-")
  on.exit(unlink(spill, recursive = TRUE), add = TRUE)
  DBI::dbExecute(con, paste("SET temp_directory =", DBI::dbQuoteString(con, spill)))
  DBI::dbExecute(con, paste("ATTACH", DBI::dbQuoteString(con, from), "AS cred_from (READ_ONLY)"))
  DBI::dbExecute(con, paste("ATTACH", DBI::dbQuoteString(con, to), "AS cred_to"))
  DBI::dbExecute(con, "COPY FROM DATABASE cred_from TO cred_to")

  # Both sides read the same way, and an empty side refuses: a lookup that
  # found no tables would otherwise compare nothing and pass.
  want <- .crd_store_rows(con, "cred_from")
  got <- .crd_store_rows(con, "cred_to")
  if (length(want) == 0L || !identical(want, got)) {
    differ <- union(setdiff(names(want), names(got)), setdiff(names(got), names(want)))
    both <- intersect(names(want), names(got))
    differ <- c(differ, both[want[both] != got[both]])
    stop("Compacting the updated store did not copy it whole",
         if (length(differ) > 0L) paste0(" (tables differ: ", paste(differ, collapse = ", "), ")"),
         if (length(want) == 0L) " (no tables found to copy)",
         "; the store is unchanged.", call. = FALSE)
  }
  DBI::dbExecute(con, "DETACH cred_from")
  DBI::dbExecute(con, "DETACH cred_to")
  DBI::dbDisconnect(con, shutdown = TRUE)
  con <- NULL

  store <- ragnar::ragnar_store_connect(to, read_only = FALSE)
  on.exit(if (!is.null(store)) try(DBI::dbDisconnect(store@con, shutdown = TRUE), silent = TRUE),
          add = TRUE)
  ragnar::ragnar_store_build_index(store)
  DBI::dbExecute(store@con, "CHECKPOINT")
  DBI::dbDisconnect(store@con, shutdown = TRUE)
  store <- NULL
  if (file.exists(paste0(to, ".wal"))) {
    stop("The compacted store kept a write-ahead log after closing; the store is unchanged.",
         call. = FALSE)
  }
  invisible(to)
}

#' Split a store source URI into bucket and key prefix
#'
#' @param source `character(1)` `s3://bucket/prefix/` URI.
#' @return A `list` with `bucket` and `prefix` (prefix may be `""`).
#' @noRd
.crd_s3_parts <- function(source) {
  if (!grepl("^s3://", source)) {
    stop("Only s3:// sources are supported for this operation, got: ", source,
         call. = FALSE)
  }
  rest <- sub("^s3://", "", source)
  bucket <- sub("/.*$", "", rest)
  prefix <- sub("^[^/]*/?", "", rest)
  if (!nzchar(bucket)) {
    stop("Could not parse a bucket from the store source: ", source, call. = FALSE)
  }
  list(bucket = bucket, prefix = prefix)
}

#' Is the bucket reachable with the current credentials?
#'
#' Distinguishing "reachable but empty" from "cannot reach" is the whole point:
#' treating an unreachable bucket as an absent manifest is how a push seeds a
#' second, rival manifest.
#'
#' @param source `character(1)` store source URI.
#' @param profile `character(1)` AWS profile name.
#' @return `TRUE` when the bucket responds, `FALSE` otherwise.
#' @noRd
.crd_s3_head_bucket <- function(source, profile = Sys.getenv("AWS_PROFILE")) {
  parts <- .crd_s3_parts(source)
  res <- .crd_aws(c("s3api", "head-bucket", "--bucket", parts$bucket), profile = profile)
  identical(res$status, 0L)
}

#' Does an object exist, and what is its ETag?
#'
#' The ETag is captured so a later write can be made conditional on the object
#' not having changed in between.
#'
#' A failed probe and a confirmed absence are reported separately. Collapsing
#' them lets a throttle or a credential refresh masquerade as "no object here",
#' which is the direction that loses data.
#'
#' @param source `character(1)` store source URI.
#' @param key `character(1)` object name relative to the source prefix.
#' @param profile `character(1)` AWS profile name.
#' @return A `list` with `exists` (`logical`), `confirmed_absent` (`logical` —
#'   only `TRUE` for a genuine 404), `etag` (`character` or `NA`) and `out`.
#' @noRd
.crd_s3_head_object <- function(source, key, profile = Sys.getenv("AWS_PROFILE")) {
  parts <- .crd_s3_parts(source)
  res <- .crd_aws(
    c("s3api", "head-object",
      "--bucket", parts$bucket,
      "--key", paste0(parts$prefix, key),
      "--query", "ETag", "--output", "text"),
    profile = profile, clean_stdout = TRUE
  )
  if (identical(res$status, 0L)) {
    # Match the ETag by shape rather than collapsing the stream, so a stray
    # line can never be welded onto the value.
    etag <- grep('^"[^"]*"$', trimws(res$out), value = TRUE)
    if (length(etag) != 1L) {
      return(list(exists = TRUE, confirmed_absent = FALSE, etag = NA_character_,
                  out = c(res$out, res$err)))
    }
    return(list(exists = TRUE, confirmed_absent = FALSE, etag = etag[1],
                out = c(res$out, res$err)))
  }
  # Anchored on the tokens the CLI emits — a bare "404" matches any request id.
  # Note 403 is deliberately NOT an absence: HeadObject returns 403 rather than
  # 404 for a missing key when the caller lacks s3:ListBucket, so treating it as
  # "no object here" would let a permissions problem read as a first push.
  txt <- c(res$out, res$err)
  absent <- any(grepl("\\(404\\)|NoSuchKey|error occurred \\(404", txt, ignore.case = TRUE)) ||
    any(grepl("Not Found", txt, fixed = TRUE))
  list(exists = FALSE, confirmed_absent = absent, etag = NA_character_,
       out = c(res$out, res$err))
}

#' Upload a file, optionally only if the remote copy is unchanged
#'
#' @param path `character(1)` local file to upload.
#' @param source `character(1)` store source URI.
#' @param key `character(1)` object name relative to the source prefix.
#' @param profile `character(1)` AWS profile name.
#' @param if_match `character(1)` ETag the remote object must still have, or
#'   `NULL`.
#' @param if_none_match `character(1)` pass `"*"` to write only when no object
#'   exists, or `NULL`.
#' @return A `list` with `status` and `out`. A precondition failure means the
#'   remote object changed under us.
#' @noRd
.crd_s3_put <- function(path, source, key, profile = Sys.getenv("AWS_PROFILE"),
                        if_match = NULL, if_none_match = NULL) {
  parts <- .crd_s3_parts(source)
  args <- c("s3api", "put-object",
            "--bucket", parts$bucket,
            "--key", paste0(parts$prefix, key),
            "--body", path)
  if (!is.null(if_match)) {
    # Silently dropping an unusable precondition turns a conditional write into
    # an unconditional one — the exact failure this helper exists to prevent.
    if (is.na(if_match) || !nzchar(if_match)) {
      stop("A precondition was requested but the ETag is missing.\n",
           "  Refusing to fall back to an unconditional write.", call. = FALSE)
    }
    args <- c(args, "--if-match", if_match)
  }
  if (!is.null(if_none_match) && nzchar(if_none_match)) {
    args <- c(args, "--if-none-match", if_none_match)
  }
  .crd_aws(args, profile = profile)
}

#' Upload a large object with `aws s3 cp`
#'
#' `s3api put-object` is a single PUT with a hard 5 GB limit and no multipart or
#' resume; `s3 cp` multiparts. Conditional writes are only needed for the
#' manifest, so the store binary has nothing to gain from `s3api` and a size
#' ceiling to lose.
#'
#' @param path `character(1)` local file.
#' @param source `character(1)` store source URI.
#' @param key `character(1)` object name relative to the source prefix.
#' @param profile `character(1)` AWS profile name.
#' @return A `list` with `status` and `out`.
#' @noRd
.crd_s3_cp_up <- function(path, source, key, profile = Sys.getenv("AWS_PROFILE")) {
  .crd_aws(c("s3", "cp", path, paste0(source, key)), profile = profile)
}

#' Did a conditional write fail in a way worth retrying?
#'
#' Covers both a precondition failure (the object changed under us) and S3's
#' `ConditionalRequestConflict`, which it returns for a conditional write
#' racing another in-flight one and documents as retryable. Not matching the
#' latter would hard-fail after the binary had already uploaded.
#'
#' @param res `list` as returned by `.crd_s3_put()`.
#' @return `TRUE` when the write should be re-merged and retried.
#' @noRd
.crd_s3_precondition_failed <- function(res) {
  # Anchored on what the CLI actually emits. A bare "412" substring matches any
  # request id, byte count or key containing those digits, which would push an
  # unrelated fatal error into the retry loop.
  !identical(res$status, 0L) &&
    any(grepl(paste0("\\(PreconditionFailed\\)|\\(412\\)|error occurred \\(412",
                     "|\\(ConditionalRequestConflict\\)|\\(409\\)"),
              c(res$out, res$err), ignore.case = TRUE))
}

#' Read git provenance for the repository containing a path
#'
#' Provenance must describe where the *store* was built, not where R happens to
#' be running. Reading the current working directory would stamp a store built
#' in one repo with the SHA of whichever repo the push was issued from — a
#' plausible-looking value that points at unrelated code.
#'
#' @param dir `character(1)` directory to read provenance for. Default `"."`.
#' @return A `list` with `repo`, `branch`, `head_sha`; elements are `NA` when
#'   the directory is not a git repository.
#' @noRd
.crd_git_provenance <- function(dir = ".") {
  run <- function(args) {
    out <- suppressWarnings(
      system2("git", c("-C", shQuote(dir), args), stdout = TRUE, stderr = FALSE)
    )
    if (!is.null(attr(out, "status")) || length(out) == 0L) NA_character_ else out[1]
  }
  url <- run(c("remote", "get-url", "origin"))
  repo <- if (is.na(url)) {
    NA_character_
  } else {
    # git@github.com:Owner/name.git and https://github.com/Owner/name.git
    sub("[.]git$", "", sub("^.*[:/]([^/]+/[^/]+?)$", "\\1", url))
  }
  list(
    repo     = repo,
    branch   = run(c("rev-parse", "--abbrev-ref", "HEAD")),
    head_sha = run(c("rev-parse", "HEAD"))
  )
}

#' Recover the embedding model from a store's own metadata
#'
#' ragnar serialises the embedding closure into `metadata.embed_func`, which
#' deparses to e.g. `function(x) ragnar::embed_ollama(x = x, model =
#' "nomic-embed-text")`. That is the artifact's own record of how it was built —
#' unlike an environment variable, which describes the machine doing the
#' pushing. The distinction is the difference between a guard and a decoration:
#' nothing in this package ever sets `CRED_EMBED_MODEL`, so a guard reading it
#' compares a default against itself.
#'
#' @param con open DBI connection to the store.
#' @return `character(1)` model name, or `NA_character_` when unreadable.
#' @noRd
.crd_store_model_from_meta <- function(con) {
  raw <- tryCatch(DBI::dbGetQuery(con, "SELECT embed_func FROM metadata")$embed_func,
                  error = function(e) NULL)
  if (is.null(raw) || length(raw) == 0L) return(NA_character_)

  fn <- tryCatch(unserialize(raw[[1]]), error = function(e) NULL)
  if (is.null(fn)) return(NA_character_)

  txt <- paste(deparse(fn), collapse = " ")
  hit <- regmatches(txt, regexpr('model[[:space:]]*=[[:space:]]*"[^"]+"', txt))
  if (length(hit) == 0L) return(NA_character_)
  sub('^model[[:space:]]*=[[:space:]]*"([^"]+)"$', "\\1", hit[1])
}

#' Describe a local store for the manifest
#'
#' Counts come from `documents` and `chunks` — store v2 carries both, and they
#' answer different questions (papers vs passages).
#'
#' @param store_path `character(1)` path to a `.duckdb` store.
#' @param built_by `character` script or function that produced the store.
#' @return A named `list` shaped like a manifest entry.
#' @noRd
.crd_store_describe <- function(store_path, built_by = "cred::crd_store_push()") {
  .crd_need(c("DBI", "duckdb"))
  chk::chk_file(store_path)

  con <- DBI::dbConnect(duckdb::duckdb(), store_path, read_only = TRUE)
  on.exit(try(DBI::dbDisconnect(con, shutdown = TRUE), silent = TRUE), add = TRUE)

  count_rows <- function(table) {
    tryCatch(
      as.integer(DBI::dbGetQuery(con, paste0("SELECT COUNT(*) AS n FROM ", table))$n),
      error = function(e) NA_integer_
    )
  }
  # Read separately from the cosmetic label: bundling them means any schema
  # drift returns NULL and silently disables the dimension guard.
  size <- tryCatch(as.integer(DBI::dbGetQuery(con, "SELECT embedding_size FROM metadata")$embedding_size[1]),
                   error = function(e) NA_integer_)
  if (is.na(size)) {
    warning("Could not read embedding_size from ", basename(store_path),
            " -- the embedding-dimension check will be skipped for this push.",
            call. = FALSE)
  }
  label <- tryCatch(as.character(DBI::dbGetQuery(con, "SELECT name FROM metadata")$name[1]),
                    error = function(e) NA_character_)

  # Prefer the store's own record over the environment; fall back loudly.
  model <- .crd_store_model_from_meta(con)
  if (is.na(model)) {
    model <- Sys.getenv("CRED_EMBED_MODEL", "nomic-embed-text")
    warning("Could not read the embedding model from ", basename(store_path),
            " -- recording '", model, "' from the environment instead. ",
            "The model recorded in the manifest may not be the one used.",
            call. = FALSE)
  }

  # The ragnar that last wrote the store, from its own stamp. A store built
  # before stamps existed falls back to this session's ragnar, loudly, as the
  # model does above -- except where the schema shows the session's ragnar
  # cannot have written it, in either direction: only a ragnar before 0.4.0
  # leaves a store in the older schema, and only 0.4.0 or later writes the
  # newer one. A push needs no ragnar floor, so either session can reach this.
  store_schema <- .crd_store_schema(con)
  ragnar_version <- .crd_ragnar_stamp_read(con)
  if (is.na(ragnar_version)) {
    session <- .crd_ragnar_session_version()
    contradicts <- !is.na(session) && !is.na(store_schema) &&
      (identical(store_schema, "pre-0.4.0") != (package_version(session) < "0.4.0"))
    ragnar_version <- if (contradicts) NA_character_ else session
    warning(basename(store_path), " records no ragnar version (built before cred stamped one) ",
            "-- recording ",
            if (contradicts) {
              paste0("none: its schema (", store_schema, ") cannot have been written by this ",
                     "session's ragnar ", session)
            } else if (is.na(session)) {
              "none, since ragnar is not installed here"
            } else {
              paste0("this session's ragnar ", session, ", which may not be the one that built it")
            },
            ". A rebuild with crd_store_build(), or a crd_store_update() that changes the store, stamps it.",
            call. = FALSE)
  }

  git <- .crd_git_provenance(dirname(store_path))

  list(
    documents       = count_rows("documents"),
    chunks          = count_rows("chunks"),
    embedding_size  = size,
    embedding_model = model,
    ragnar_version  = ragnar_version,
    store_schema    = store_schema,
    store_name      = label,
    bytes           = unname(file.size(store_path)),
    md5             = tolower(unname(tools::md5sum(store_path))),
    repo            = git$repo,
    branch          = git$branch,
    head_sha        = git$head_sha,
    built_by        = built_by,
    date_completed  = format(as.POSIXct(Sys.time(), tz = "UTC"), "%Y-%m-%dT%H:%M:%SZ")
  )
}

#' Merge one store entry into an existing manifest
#'
#' The manifest describes **every** store in the bucket, so a push that
#' rebuilds it from the current run alone orphans the stores it did not push —
#' the pull side then reports "not in log.json" for a file plainly sitting in
#' the bucket. This function is the guarantee against that: it is pure, and
#' every entry other than `name` comes through untouched, including entries
#' whose shape this version of cred does not recognise.
#'
#' The entry for `name` is replaced whole, with one exception: when the new
#' entry carries no `notes` and the old one does, the old `notes` is kept, so
#' a push without `notes` does not erase a caveat an earlier push recorded
#' (#26). An old entry that is not a list has no notes to keep.
#'
#' @param existing `list` parsed manifest, or `NULL` for a fresh one.
#' @param name `character(1)` store name to add or replace.
#' @param entry `list` manifest entry for `name`.
#' @return The merged manifest as a `list`.
#' @noRd
.crd_manifest_merge <- function(existing, name, entry) {
  chk::chk_string(name)
  if (is.null(existing)) existing <- list()
  if (is.null(existing$stores)) existing$stores <- list()

  merged <- existing
  old <- existing$stores[[name]]
  # `[[`, not `$`: `$` partial-matches, so an old `notes_private` would answer for `notes`.
  if (is.null(entry[["notes"]]) && is.list(old) && !is.null(old[["notes"]])) entry$notes <- old[["notes"]]
  merged$stores[[name]] <- entry
  merged$date_updated <- format(as.POSIXct(Sys.time(), tz = "UTC"), "%Y-%m-%dT%H:%M:%SZ")
  merged$manifest_note <-
    "Provenance is per store. Push must merge into this file, never replace it."
  merged$generating_script <- "cred::crd_store_push()"
  merged
}

#' Warn when a store's embedding model differs from the rest of the corpus
#'
#' @param manifest `list` existing manifest.
#' @param name `character(1)` store being pushed.
#' @param model `character(1)` this store's embedding model.
#' @param allow `logical(1)` proceed despite a mismatch.
#' @return `NULL`, invisibly.
#' @noRd
#' Normalise an embedding-model label for comparison
#'
#' Existing manifest entries record the provider inline
#' (`"nomic-embed-text (ollama)"`) while the model read out of a store's own
#' `embed_func` is bare (`"nomic-embed-text"`). Comparing the raw strings would
#' flag every push against the existing corpus as a mismatch — a guard that
#' cries wolf gets `allow_model_mismatch = TRUE` pasted into a script, which
#' disables it for the case that matters.
#'
#' @param x `character` model labels.
#' @return `character` normalised labels.
#' @noRd
.crd_model_norm <- function(x) {
  x <- tolower(trimws(as.character(x)))
  x <- sub("[[:space:]]*\\([^)]*\\)[[:space:]]*$", "", x)  # drop " (ollama)"
  trimws(x)
}

.crd_check_model <- function(manifest, name, model, allow, size = NA_integer_) {
  others <- manifest$stores[names(manifest$stores) != name]
  field <- function(key, cast) {
    v <- vapply(others, function(e) {
      if (is.null(e[[key]])) cast(NA) else cast(e[[key]][1])
    }, cast(NA))
    unique(v[!is.na(v)])
  }
  models <- field("embedding_model", as.character)
  sizes <- field("embedding_size", as.integer)

  # embedding_size is read out of the store's own metadata table, so it is a
  # property of the artifact. The model string comes from the pusher's
  # environment and is only a label — checking it alone would let the exact
  # case this guard exists for pass, while recording the wrong model.
  size_conflict <- !is.na(size) && length(sizes) > 0L && !(size %in% sizes)
  model_conflict <- length(models) > 0L &&
    !(.crd_model_norm(model) %in% .crd_model_norm(models))
  if (!size_conflict && !model_conflict) return(invisible(NULL))

  msg <- paste0(
    "Embedding mismatch for '", name, "'.\n",
    "  this store: ", model, " (dimension ", if (is.na(size)) "unknown" else size, ")\n",
    "  already in the manifest: ", paste(models, collapse = ", "),
    " (dimension ", paste(sizes, collapse = ", "), ")\n",
    if (size_conflict) {
      "  The embedding DIMENSION differs, which is read from the store itself -- this is a real
  incompatibility, not just a label mismatch.\n"
    } else {
      ""
    },
    "  Results are not comparable across stores embedded with different models."
  )
  if (!allow) {
    stop(msg, "\n  Pass allow_model_mismatch = TRUE if this is a deliberate migration.",
         call. = FALSE)
  }
  warning(msg, call. = FALSE)
  invisible(NULL)
}

#' Push a ragnar evidence store and merge it into the shared manifest
#'
#' Uploads a built store and records it in the bucket's single `log.json`
#' manifest, **merging** rather than replacing. The manifest describes every
#' store in the bucket, so a push built from the current run alone silently
#' orphans the others — the pull side then reports "not in log.json" for a file
#' plainly present. That failure has been observed in practice.
#'
#' Three deliberate refusals, each guarding a way the manifest can be corrupted:
#'
#' * **An unreadable manifest aborts the push.** Only a *confirmed* absence —
#'   bucket reachable, object missing — is treated as "no manifest yet", and
#'   even then `create_manifest = TRUE` is required. A wrong prefix in
#'   `cred.store_source` produces exactly the same 404 as a genuine first push.
#' * **A concurrent push cannot clobber this one.** The manifest is written
#'   conditional on the ETag read at the start; a competing write fails the
#'   precondition, and the merge is retried against the newer manifest.
#' * **A store with an unflushed WAL is refused**, since its md5 does not
#'   describe what a puller would open.
#'
#' The store binary is uploaded before the manifest that describes it, so a
#' failed manifest write leaves the new binary in place under the old md5 and
#' pulls of that store fail until the push is re-run. Both failure messages say
#' so. Removing the window entirely means content-addressed keys
#' (`<name>-<md5>.duckdb`), which is a change to the shared bucket layout and
#' belongs with the infrastructure rather than here.
#'
#' Each entry describes the store from the file itself: its counts, its
#' embedding size and model, `ragnar_version` (the ragnar that last built or
#' updated it, from the stamp [crd_store_build()] and [crd_store_update()]
#' write into the store) and `store_schema` (`"0.4.0"` or `"pre-0.4.0"`: ragnar
#' 0.4.0 upgrades an older store's schema when it opens it read-write, and
#' ragnar 0.3.x cannot ingest into an upgraded one). A store built before the
#' stamp existed is recorded with this session's ragnar, with a warning saying
#' so, or with none where ragnar is not installed or where the store's schema
#' rules out the session's ragnar (only a ragnar before 0.4.0 writes the older
#' schema, and only 0.4.0 or later the newer one).
#'
#' Building the store is [crd_store_build()]; reading it back is
#' [crd_store_connect()]. Bucket policy, IAM and retention are infrastructure
#' concerns and deliberately live outside this package.
#'
#' @param store_path `character(1)` path to the `.duckdb` store to upload.
#' @param source `character(1)` destination URI holding the stores and
#'   `log.json`. Defaults to `getOption("cred.store_source")`, then
#'   `CRED_STORE_SOURCE`. Shape `s3://<bucket>/<prefix>/`.
#' @param name `character(1)` store name in the manifest. Defaults to the file
#'   name without its extension.
#' @param profile `character(1)` AWS profile. Default `AWS_PROFILE`.
#' @param built_by `character` what produced the store, recorded in the entry.
#' @param dry_run `logical(1)` print a manifest preview and upload nothing.
#'   By default, the preview includes only this store's entry. Default `FALSE`.
#' @param create_manifest `logical(1)` allow writing a manifest where none
#'   exists. Default `FALSE`. The create path is still conditional
#'   (`--if-none-match "*"`), so two simultaneous first pushes cannot silently
#'   overwrite one another.
#' @param allow_model_mismatch `logical(1)` push despite a differing embedding
#'   model. Default `FALSE`.
#' @param max_retries `integer(1)` conditional-write retries before giving up.
#'   Default `3L`.
#' @param show_full_manifest `logical(1)` print every store's manifest entry
#'   during a dry run. Use this only when the output can be shared safely.
#'   Default `FALSE`.
#' @param notes `character(1)` a free-text caveat recorded as the entry's
#'   `notes`, such as what the store leaves out. Default `NULL` keeps the notes
#'   an earlier push recorded; `""` replaces them with an empty note.
#' @return Invisibly, the merged manifest as a `list`.
#' @export
#' @examples
#' \dontrun{
#' options(cred.store_source = "s3://<bucket>/<prefix>/")
#'
#' # Always dry-run first — previews this store's entry, uploads nothing.
#' crd_store_push("data/rag/vca_refs.duckdb", dry_run = TRUE)
#'
#' crd_store_push("data/rag/vca_refs.duckdb")
#' }
crd_store_push <- function(store_path,
                           source = getOption("cred.store_source"),
                           name = NULL,
                           profile = Sys.getenv("AWS_PROFILE"),
                           built_by = "cred::crd_store_push()",
                           dry_run = FALSE,
                           create_manifest = FALSE,
                           allow_model_mismatch = FALSE,
                           max_retries = 3L,
                           show_full_manifest = FALSE,
                           notes = NULL) {
  chk::chk_string(store_path)
  chk::chk_flag(dry_run)
  chk::chk_flag(create_manifest)
  chk::chk_flag(allow_model_mismatch)
  chk::chk_whole_number(max_retries)
  chk::chk_flag(show_full_manifest)
  if (!is.null(notes)) chk::chk_string(notes)
  chk::chk_file(store_path)

  store_path <- path.expand(store_path)
  if (is.null(name)) name <- sub("[.]duckdb$", "", basename(store_path))
  chk::chk_string(name)

  # An unflushed WAL means the file's md5 does not describe what a puller opens.
  wal <- paste0(store_path, ".wal")
  if (file.exists(wal)) {
    stop("Refusing to push '", name, "': a write-ahead log is present at\n  ", wal,
         "\n  Open and cleanly disconnect the store first so the WAL is flushed.",
         call. = FALSE)
  }

  .crd_need(c("DBI", "duckdb"))
  source <- .crd_store_source(source)

  # Unreachable must never be mistaken for empty.
  if (!.crd_s3_head_bucket(source, profile = profile)) {
    stop("Cannot reach the bucket behind ", source, "\n",
         "  Check credentials, profile (", if (nzchar(profile)) profile else "<none>",
         ") and network. Refusing to push rather than risk writing a rival manifest.",
         call. = FALSE)
  }

  head <- .crd_s3_head_object(source, "log.json", profile = profile)
  if (!head$exists && !head$confirmed_absent) {
    stop("Could not determine whether a manifest exists at ", source, "log.json\n  ",
         paste(head$out, collapse = "\n  "),
         "\n  This is not a 404 -- refusing to push rather than guess.", call. = FALSE)
  }
  if (head$exists && is.na(head$etag)) {
    stop("Read the manifest at ", source, "log.json but could not obtain its ETag.\n",
         "  Refusing to push: without it a concurrent write cannot be detected.",
         call. = FALSE)
  }
  if (!head$exists && !create_manifest) {
    stop("No manifest at ", source, "log.json\n",
         "  The bucket is reachable, so this prefix has no manifest yet.\n",
         "  If that is intended, pass create_manifest = TRUE.\n",
         "  If not, check getOption(\"cred.store_source\") -- a wrong prefix looks",
         " exactly like this.", call. = FALSE)
  }

  existing <- if (head$exists) .crd_manifest_read(source, profile = profile) else NULL
  entry <- .crd_store_describe(store_path, built_by = built_by)
  if (!is.null(notes)) entry$notes <- notes
  if (!is.null(existing)) {
    .crd_check_model(existing, name, entry$embedding_model, allow_model_mismatch,
                     size = entry$embedding_size)
  }
  merged <- .crd_manifest_merge(existing, name, entry)

  if (dry_run) {
    message("[dry run] would upload ", store_path, " -> ", source, name, ".duckdb")
    message("[dry run] merged manifest would hold: ",
            paste(names(merged$stores), collapse = ", "))
    preview <- merged
    if (!show_full_manifest) {
      preview$stores <- stats::setNames(list(merged$stores[[name]]), name)
    }
    cat(jsonlite::toJSON(preview, auto_unbox = TRUE, pretty = TRUE,
                         null = "null", na = "null"), "\n")
    return(invisible(merged))
  }

  message("Uploading ", name, ".duckdb (", round(entry$bytes / 1048576), " MB)")
  up <- .crd_s3_cp_up(store_path, source, paste0(name, ".duckdb"), profile = profile)
  if (!identical(up$status, 0L)) {
    stop("Store upload failed for '", name, "'.\n  ", paste(up$out, collapse = "\n  "),
         call. = FALSE)
  }

  # Every write is conditional. When the manifest existed on entry the write is
  # gated on its ETag; when it did not, `--if-none-match *` means a concurrent
  # first push loses the race rather than silently replacing the winner.
  stale_warning <- paste0(
    "\n  The store binary uploaded, but the manifest still describes the previous one,",
    "\n  so crd_store_connect(\"", name, "\") will fail on md5 for everyone until this",
    "\n  push is re-run. Re-run it."
  )
  etag <- head$etag
  existed <- head$exists

  for (attempt in seq_len(max(1L, max_retries))) {
    tmp <- file.path(tempdir(), paste0("cred-log-out-", Sys.getpid(), ".json"))
    # na = "null" matters: jsonlite renders NA_integer_ as the STRING "NA",
    # which would land a wrong-typed value in the shared manifest for good.
    jsonlite::write_json(merged, tmp, auto_unbox = TRUE, pretty = TRUE,
                         null = "null", na = "null")
    res <- .crd_s3_put(tmp, source, "log.json", profile = profile,
                       if_match = if (existed) etag else NULL,
                       if_none_match = if (!existed) "*" else NULL)
    unlink(tmp)

    if (identical(res$status, 0L)) {
      message("Manifest updated -- now holds: ",
              paste(names(merged$stores), collapse = ", "))
      return(invisible(merged))
    }
    if (!.crd_s3_precondition_failed(res)) {
      stop("Manifest write failed for '", name, "'.\n  ",
           paste(c(res$out, res$err), collapse = "\n  "), stale_warning, call. = FALSE)
    }

    message("Manifest changed under us -- re-merging (attempt ", attempt, ")")
    head <- .crd_s3_head_object(source, "log.json", profile = profile)

    # A re-probe that is not a clean read must abort. Treating it as absence
    # would drop the precondition and clobber the very manifest the retry
    # exists to protect.
    if (!head$exists || is.na(head$etag)) {
      stop("Lost track of the manifest at ", source, "log.json while retrying.\n  ",
           paste(head$out, collapse = "\n  "),
           "\n  Refusing to write without a precondition.", stale_warning,
           call. = FALSE)
    }
    etag <- head$etag
    existed <- TRUE
    merged <- .crd_manifest_merge(
      .crd_manifest_read(source, profile = profile), name, entry
    )
  }

  stop("Gave up after ", max_retries, " conditional-write attempts on ", source,
       "log.json\n  Another process is pushing concurrently.", stale_warning,
       call. = FALSE)
}
