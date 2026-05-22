# OpenAI ChatGPT Shopping — Commerce Product Feed (SQL Server + SSIS)

> Daily product-catalog export pipeline that publishes ~237K SKUs into OpenAI's ChatGPT Shopping discovery surface via the **OpenAI Commerce specification**. Built on SQL Server + SSIS, ported from an existing Google Shopping feed implementation.

![SQL Server](https://img.shields.io/badge/SQL%20Server-T--SQL-CC2927?logo=microsoftsqlserver&logoColor=white)
![SSIS](https://img.shields.io/badge/SSIS-Visual%20Studio-1976D2?logo=microsoftsqlserver&logoColor=white)
![OpenAI](https://img.shields.io/badge/OpenAI-Commerce%20Spec-412991?logo=openai&logoColor=white)

---

## Scope

OpenAI announced the Commerce specification for product discovery inside ChatGPT — store catalogues can publish a daily feed and products surface in ChatGPT shopping search / recommendation. For a high-volume automotive e-commerce catalogue (~231K main products + ~6K apparel SKUs), the daily feed:

1. Snapshots inventory + pricing + availability state at a stable time of day
2. Runs vendor-stock fallback logic so Special-Order SKUs with vendor coverage stay in the feed
3. Truncates / reformats fields to fit the OpenAI Commerce spec (different from Google Shopping)
4. Exports a structured file to a network drive that OpenAI ingests

The pipeline was **modelled on the existing Google Shopping feed**, then adapted field-by-field. Most of the engineering effort was in spotting the differences between the two specs.

---

## Architecture

```mermaid
flowchart LR
    subgraph Sources["Source Systems"]
        SkuBus[(SkuBusiness)]
        BrandBus[(BrandsBusiness)]
        SiteSpec[(SkuSiteSpecific)]
        ProdSpec[(ProductsSiteSpecific)]
        Media[(SkuMediaResources)]
        Vendor[(NARV Vendor Stock)]
    end

    subgraph Staging["Staging Layer (SQL Server)"]
        Proc1[SP: PopulateTemp_OpenAIBaseData]
        Proc2[SP: PopulateTemp_OpenAIApparelData]
        Stage1[(TEMP_OpenAIBaseData)]
        Stage2[(TEMP_OpenAIBaseData_Apparel)]
    end

    subgraph SSIS["SSIS Package: DataExport_OpenAIMerchantFeed.dtsx"]
        Exec[Execute SQL Tasks]
        Export[Export to flat file]
        File[OpenAI feed file<br/>OpenAI Commerce spec format]
    end

    subgraph Delivery
        NDrive[Mapped network drive<br/>MerchantFeeds/OpenAI/]
        OpenAI[OpenAI Commerce<br/>ingest endpoint]
    end

    SkuBus --> Proc1
    BrandBus --> Proc1
    SiteSpec --> Proc1
    ProdSpec --> Proc1
    Media --> Proc1
    Vendor --> Proc1
    Proc1 --> Stage1

    SkuBus --> Proc2
    Proc2 --> Stage2

    Stage1 --> Exec
    Stage2 --> Exec
    Exec --> Export
    Export --> File
    File --> NDrive
    NDrive --> OpenAI
```

---

## Field mapping — Google Shopping → OpenAI Commerce

The two specs share concepts but use different field names and structures.

| Google Shopping field | OpenAI Commerce field | Notes |
|---|---|---|
| `link` | `url` | Same content, renamed |
| `image_link` | `image_url` | Same content, renamed |
| `product_type` | `product_category` | Same content, renamed |
| `price` (e.g. `42.01`) | `price` (e.g. `"42.01 USD"`) | OpenAI requires currency suffix as string, not numeric |
| `shipping` (nested object) | `shipping` (colon-delimited string `US:::12.99 USD`) | Spec divergence — biggest rewrite |
| `availability` (`in stock`) | `availability` (`in_stock`) | Underscore convention |
| `<g:...>` XML namespace prefix | (removed) | OpenAI is JSON / flat, no namespace |
| wrapped in `<item>...</item>` | flat records | Removed wrappers |

Removed entirely (not in OpenAI spec): `identifier_exists`, `expiration_date`, `custom_label_1`, `custom_variant1_category`, `inventory_quantity`.

---

## Staging schema

### `TEMP_OpenAIBaseData` (main products)

| Column | Type | Notes |
|---|---|---|
| `item_id` | varchar | SKU, uppercase |
| `url` | varchar | Constructed with **lowercase** SKU path |
| `title` | varchar(150) | Truncated to OpenAI's 150-char limit |
| `description` | varchar(4900) | Truncated to fit under OpenAI's 5,000-char limit |
| `brand`, `mpn`, `gtin` | varchar | Identity fields |
| `condition` | varchar | Hardcoded `"new"` for this catalogue |
| `availability` | varchar | `in_stock` / `out_of_stock` |
| `price` | **varchar(50)** | Was MONEY in Google feed; OpenAI needs `"42.01 USD"` format |
| `sale_price` | varchar(50) | Same format; only populated when product is on sale |
| `image_url` | varchar | From SkuMediaResources (Order 1, Category 10) with ImageLarge fallback |
| `product_category` | varchar | `"Department > Section > PartType"` |
| `shipping` | varchar | `US:::12.99 USD` or `US:::0.00 USD` for free shipping |
| `seller_name` | varchar | Shortened brand name |
| `is_eligible_search` | bit/string | `"true"` |
| `is_eligible_checkout` | bit/string | `"false"` (checkout not enabled in this rollout) |

### `TEMP_OpenAIBaseData_Apparel` (clothing SKUs)

Adds: `color`, `size`, `gender`, `age_group`, `size_system`.

---

## Stored procedure logic — main steps

1. **Oracle SO Valid Stock Feed** — identify Special-Order SKUs that have valid stock through vendor NARV (Next Available Replenishment Vendor) data. Even with on-hand qty − demand ≤ 0, if vendor stock is available, the SKU stays in the feed.

2. **Exclusion tables** — `PartsLight.dbo.GoogleExclusions_SKU` for SKU-level and prefix-level exclusions (e.g., clothing routed to Apparel proc, no-image SKUs dropped, call-to-order-only suppressed).

3. **Truncate + insert into staging** — `TEMP_OpenAIBaseData` is truncated daily and reloaded with the fresh snapshot.

4. **Field transformations** —
   - `item_id`: SKU as-is, uppercase
   - `url`: product URL with **lowercase** SKU path
   - `title`: truncate to 150 chars
   - `description`: truncate to 4,900 chars (5,000 hard limit)
   - `price` / `sale_price`: append `" USD"` suffix → `"42.01 USD"`
   - `shipping`: colon-delimited `US:::<amount> USD`
   - `availability`: `in_stock` only for items meeting all eligibility checks
   - `image_url`: SkuMediaResources priority pick with fallback chain
   - `product_category`: three-level `Department > Section > PartType` hierarchy

5. **Final exclusion sweep** — drop any of: SKU/prefix excluded, clothing routed elsewhere, no product image, call-to-order, cart-denied, restricted part types (Air Respirators, Dust Mask Components, Knives), open-box/shop-damaged, kit/combo, core charge items.

---

## Repository layout

```
.
├── sql/
│   ├── 01_tables.sql                          # CREATE staging tables
│   ├── 02_sp_populate_openai_base.sql         # Main stored procedure
│   ├── 03_sp_populate_openai_apparel.sql      # Apparel stored procedure
│   └── 04_field_transforms_reference.sql      # Snippets for currency, truncation, category
├── ssis/
│   ├── DataExport_OpenAIMerchantFeed.dtsx.md  # SSIS package design notes (not the binary)
│   └── execute-package.ps1                    # CLI invocation for scheduled task
├── samples/
│   ├── openai_test_feed_10rows.json           # Anonymised sample output
│   └── openai_commerce_spec_field_reference.md
└── docs/
    ├── google-to-openai-migration-notes.md
    └── exclusion-rules.md
```

---

## Key engineering decisions

### 1. Clone-and-adapt over greenfield
- The Google Shopping feed had years of edge-case handling baked in (exclusions, vendor-stock fallback, image priority logic)
- Building from scratch would have lost institutional knowledge
- Adapted the existing `DataExport` SSIS package as a sibling rather than a replacement — both feeds run daily

### 2. Currency-as-string was the trickiest field
- Google accepts numeric price; OpenAI requires `"42.01 USD"` strings
- Means the staging column type changed from `MONEY` to `VARCHAR(50)`
- Side effect: any downstream report joining on `price` needs an explicit cast

### 3. Description truncation under the limit, not at the limit
- OpenAI hard limit: 5,000 chars
- Set proc truncation to 4,900 — gives 100-char buffer for any per-row adjustments (e.g., appending availability flag during transformation)

### 4. `is_eligible_checkout: false` for rollout phase
- The catalogue connector launches in discovery-only mode (products surface in ChatGPT search but checkout happens on the seller site)
- Field is wired into the schema so flipping it to `true` is a single config change when checkout integration is approved

---

## Skills demonstrated

- T-SQL stored procedure design for large-catalogue ETL (~237K rows / day)
- SSIS package operations (Visual Studio for data tooling)
- API-spec migration (Google Shopping → OpenAI Commerce)
- Vendor-stock fallback business logic
- Field-level transformation (truncation, format conversion, category hierarchy)
- Daily-feed delivery pipeline (SQL Server → SSIS → flat file → mapped network drive)

---

## License

MIT — see [LICENSE](LICENSE).

All sample data and procedure references are abstracted. No real catalogue rows, no real network paths, no real server hostnames are present.
