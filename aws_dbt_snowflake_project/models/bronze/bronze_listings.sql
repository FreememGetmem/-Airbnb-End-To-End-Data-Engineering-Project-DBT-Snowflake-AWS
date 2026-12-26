{{ config(
    materialized='incremental',
    unique_key='LISTING_ID'
) }}

SELECT * FROM {{ source('staging', 'listings') }}

{% if is_incremental() %}
    WHERE CREATED_AT > (
        SELECT COALESCE(MAX(CREATED_AT), TO_TIMESTAMP('1900-01-01'))
        FROM {{ this }}
    )
{% endif %}