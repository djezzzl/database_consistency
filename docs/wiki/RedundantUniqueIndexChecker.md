This checker helps to identify redundant uniqueness on some indexes. Assuming you have a unique index in the database that covers columns A and B (order is not important) and another unique index that covers column A only. In this case, the first unique constraint is redundant as it is covered by the second one.

A unique index with `NULLS NOT DISTINCT` (PostgreSQL 15+) is reported only when it is covered by another index with `NULLS NOT DISTINCT`, because a regular unique index allows repeated `NULL` values. This requires ActiveRecord 7.1+. Older versions don't expose the option, so check such an index yourself before removing it.

An invalid index, which PostgreSQL leaves behind when building an index concurrently fails, never makes another index redundant (ActiveRecord 7.1+).
