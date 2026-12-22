# Dead

Fixture (tests/test_doc_links.gd): links that lead nowhere. Must fail.

- A [file](no_such_file.md) that doesn't exist.
- A [heading](target.md#no-such-heading) the file doesn't have.
- A [heading](#not-here) this file doesn't have.
- An ![image](no_such_image.png "With a title").
- An [anchor](target.md#Two-Words) that isn't in lower case.
- A link whose text runs over two lines, [the first and
  the second](no_such_dir/target.md).

One [outside the repo](../../../../outside.md).

[reference]: no_such_reference.md

```md
[In a fence](no_such_file.md)
```

A comment in a fence [is no heading](target.md#in-a-fence).
