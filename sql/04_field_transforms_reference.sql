-- Reference snippets for the field-level transformations applied
-- inside the populate stored procedures. These are the differences
-- between the Google Shopping feed and the OpenAI Commerce spec.

-- ----------------------------------------------------------------
-- 1. PRICE — convert MONEY to "<amount> USD" string
-- ----------------------------------------------------------------
-- Google feed (numeric)
DECLARE @priceMoney MONEY = 42.01;

-- OpenAI feed (currency-suffixed string)
DECLARE @priceOpenAI VARCHAR(50) =
    CAST(CAST(@priceMoney AS DECIMAL(18,2)) AS VARCHAR(50)) + ' USD';
-- Result: "42.01 USD"


-- ----------------------------------------------------------------
-- 2. URL — SKU portion must be lowercase
-- ----------------------------------------------------------------
DECLARE @sku VARCHAR(64) = 'PROC-12345';
SELECT 'https://www.example.com/parts/' + LOWER(@sku) + '/'
-- Result: "https://www.example.com/parts/proc-12345/"


-- ----------------------------------------------------------------
-- 3. TITLE — truncate to 150 chars
-- ----------------------------------------------------------------
DECLARE @title VARCHAR(500) = 'Long product title that exceeds the OpenAI 150-char ceiling, etc...';
SELECT LEFT(@title, 150)
-- Trailing whitespace cleanup happens at insert time


-- ----------------------------------------------------------------
-- 4. DESCRIPTION — truncate to 4900 chars (100-char buffer under 5000 cap)
-- ----------------------------------------------------------------
DECLARE @description VARCHAR(MAX) = N'...';
SELECT LEFT(@description, 4900)


-- ----------------------------------------------------------------
-- 5. SHIPPING — colon-delimited string (NOT nested JSON)
-- ----------------------------------------------------------------
-- Google feed (nested object):  { "country":"US", "service":"Ground", "price":"12.99 USD" }
-- OpenAI feed (flat string):    "US:::12.99 USD"   or   "US:::0.00 USD"  (free shipping)

DECLARE @shipCost MONEY = 12.99;
DECLARE @shipString VARCHAR(128) =
    'US:::' + CAST(CAST(@shipCost AS DECIMAL(18,2)) AS VARCHAR(50)) + ' USD';
-- Result: "US:::12.99 USD"


-- ----------------------------------------------------------------
-- 6. AVAILABILITY — underscore convention
-- ----------------------------------------------------------------
-- Google feed:  "in stock" / "out of stock"
-- OpenAI feed:  "in_stock" / "out_of_stock"


-- ----------------------------------------------------------------
-- 7. PRODUCT CATEGORY — three-level hierarchy
-- ----------------------------------------------------------------
DECLARE @dept VARCHAR(128) = 'Engine';
DECLARE @section VARCHAR(128) = 'Air Intake';
DECLARE @partType VARCHAR(128) = 'Filters';

SELECT @dept + ' > ' + @section + ' > ' + @partType
-- Result: "Engine > Air Intake > Filters"


-- ----------------------------------------------------------------
-- 8. IMAGE URL — priority chain with fallback
-- ----------------------------------------------------------------
-- 1st priority: SkuMediaResources where Order=1 AND Category=10 (primary image)
-- Fallback:    SkuMediaResources.ImageLarge

SELECT COALESCE(
    (SELECT TOP 1 ImageUrl FROM SkuMediaResources
        WHERE Sku = @sku AND [Order] = 1 AND Category = 10),
    (SELECT TOP 1 ImageLarge FROM SkuMediaResources
        WHERE Sku = @sku)
) AS image_url;
