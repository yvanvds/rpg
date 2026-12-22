# Live

Fixture (tests/test_doc_links.gd): links that lead somewhere, and text that
is no link. Must pass.

- [A file](target.md), [a folder](../doc_links/), [this file](#live), a
  [file from the root](/tests/fixtures/doc_links/target.md) and
  [one in brackets](<target.md>).
- [A heading](target.md#two-words), [one with a number](target.md#twice-2),
  [`one with code`](target.md#a-link-and-code_name "And a title") and
  [one that is escaped](target.md#caf%C3%A9-au-lait).
- [A line of a script](names_docs.gd#L3).
- [Another site](https://example.com/no_such_file.md#nor-heading) and
  [an address](mailto:someone@example.com).
- `[a code span](no_such_file.md)` and ``[one with a ` in it](no_such_file.md)``,
  and one over `two lines
  [with a link](no_such_file.md)`.

[reference]: target.md#closed

~~~md
[In a fence](no_such_file.md)
```
[Still in it](no_such_file.md)
~~~
