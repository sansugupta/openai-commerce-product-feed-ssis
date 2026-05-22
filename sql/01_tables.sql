-- Staging tables for OpenAI Commerce product feed.
-- Truncated and reloaded daily by the populate stored procedures.

IF OBJECT_ID('dbo.TEMP_OpenAIBaseData', 'U') IS NOT NULL
    DROP TABLE dbo.TEMP_OpenAIBaseData;
GO

CREATE TABLE dbo.TEMP_OpenAIBaseData (
    item_id                 VARCHAR(64)   NOT NULL,    -- SKU, uppercase
    url                     VARCHAR(512)  NOT NULL,    -- lowercase SKU in path
    title                   VARCHAR(150)  NOT NULL,    -- truncated to OpenAI spec limit
    description             VARCHAR(4900) NULL,        -- 100-char buffer under 5000 cap
    brand                   VARCHAR(128)  NULL,
    mpn                     VARCHAR(128)  NULL,
    gtin                    VARCHAR(64)   NULL,
    condition               VARCHAR(32)   NOT NULL,    -- "new"
    availability            VARCHAR(32)   NOT NULL,    -- "in_stock" / "out_of_stock"
    price                   VARCHAR(50)   NOT NULL,    -- "42.01 USD"
    sale_price              VARCHAR(50)   NULL,        -- "39.99 USD"
    image_url               VARCHAR(512)  NULL,
    product_category        VARCHAR(256)  NULL,        -- "Department > Section > PartType"
    shipping                VARCHAR(128)  NULL,        -- "US:::12.99 USD"
    seller_name             VARCHAR(128)  NOT NULL,
    seller_url              VARCHAR(256)  NULL,
    return_policy           VARCHAR(256)  NULL,
    is_eligible_search      VARCHAR(8)    NOT NULL,    -- "true"
    is_eligible_checkout    VARCHAR(8)    NOT NULL,    -- "false" in rollout phase
    target_countries        VARCHAR(32)   NULL,
    listing_has_variations  VARCHAR(8)    NULL,
    inserted_at             DATETIME      NOT NULL DEFAULT GETDATE(),

    CONSTRAINT PK_TEMP_OpenAIBaseData PRIMARY KEY CLUSTERED (item_id)
);
GO

CREATE INDEX IX_TEMP_OpenAIBaseData_brand
    ON dbo.TEMP_OpenAIBaseData(brand);

CREATE INDEX IX_TEMP_OpenAIBaseData_availability
    ON dbo.TEMP_OpenAIBaseData(availability)
    WHERE availability = 'in_stock';
GO


IF OBJECT_ID('dbo.TEMP_OpenAIBaseData_Apparel', 'U') IS NOT NULL
    DROP TABLE dbo.TEMP_OpenAIBaseData_Apparel;
GO

CREATE TABLE dbo.TEMP_OpenAIBaseData_Apparel (
    item_id                 VARCHAR(64)   NOT NULL,
    url                     VARCHAR(512)  NOT NULL,
    title                   VARCHAR(150)  NOT NULL,
    description             VARCHAR(4900) NULL,
    brand                   VARCHAR(128)  NULL,
    mpn                     VARCHAR(128)  NULL,
    condition               VARCHAR(32)   NOT NULL,
    availability            VARCHAR(32)   NOT NULL,
    price                   VARCHAR(50)   NOT NULL,
    sale_price              VARCHAR(50)   NULL,
    image_url               VARCHAR(512)  NULL,
    product_category        VARCHAR(256)  NULL,
    shipping                VARCHAR(128)  NULL,
    seller_name             VARCHAR(128)  NOT NULL,
    return_policy           VARCHAR(256)  NULL,
    is_eligible_search      VARCHAR(8)    NOT NULL,
    is_eligible_checkout    VARCHAR(8)    NOT NULL,

    -- Apparel-specific (OpenAI Commerce spec)
    color                   VARCHAR(64)   NULL,
    size                    VARCHAR(32)   NULL,
    gender                  VARCHAR(16)   NULL,    -- male / female / unisex / kids
    age_group               VARCHAR(16)   NULL,    -- adult / kids / infant / toddler
    size_system             VARCHAR(8)    NULL,    -- US / UK / EU

    inserted_at             DATETIME      NOT NULL DEFAULT GETDATE(),

    CONSTRAINT PK_TEMP_OpenAIBaseData_Apparel PRIMARY KEY CLUSTERED (item_id)
);
GO
