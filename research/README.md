# Research

What is known about the systems cred works with, so it is not re-derived. Each file carries
its own date, issues and source.

| file | covers |
|---|---|
| [zotero-sqlite.md](zotero-sqlite.md) | Libraries, keys, the trash, Zotero's best-attachment rule, Zotero 10's write-ahead log and item versions, as cred's lookups rely on them |
| [ollama-embedding-context.md](ollama-embedding-context.md) | The embedding model's token limit, which input Ollama truncates and which it refuses, and where ragnar's ingest turns one bad input into a lost build |
| [ragnar-versions.md](ragnar-versions.md) | Which ragnar cred supports, and whether a store built by one ragnar can be read and written by another: 0.4.0's schema upgrade and what it costs |
| [store-pages.md](store-pages.md) | Where each PDF page starts in a store's text: how a page is located in the markdown reader's text, how often it is (82.4 % of 891 pages), and what a search's page range means |
| [ragnar-store-update.md](ragnar-store-update.md) | What changing a built store relies on: why ragnar's skip saves cred nothing, deleting under a pre-0.4.0 store's foreign key, index statistics after a removal, WAL replay |
| [citation-extraction.md](citation-extraction.md) | Which `@key`s the audit reads against what pandoc renders: the measurement on real chapters, HTML comments, the forms that still differ, and Quarto cross-references |

Naming: `<topic>.md`, revised in place, from 2026-10-30.
