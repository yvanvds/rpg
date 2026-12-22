extends RefCounted
## Doc link fixture (tests/test_doc_links.gd): names documents that exist
## (docs/DESIGN.md, "UI"; res://docs/WORLD.md) and two that don't. Must fail.
## See docs/no_such_doc.md.

## Not the project's: https://example.com/docs/elsewhere.md, docs/*.md.
const DOC := "res://docs/design/no-such-concept.md"
