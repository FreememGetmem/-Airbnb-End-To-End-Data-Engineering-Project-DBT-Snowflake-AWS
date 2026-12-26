{%
    set configs = [
        {
            "table" : "AIRBNB.SILVER.SILVER_BOOKINGS",
            "columns" : "*",
            "alias" : "SILVER_bookings"
        },
        {
            "table" : "AIRBNB.SILVER.SILVER_LISTINGS",
            "columns" : ["BATHROOMS", "CITY", "COUNTRY", "ACCOMMODATES", "PRICE_PER_NIGHT", "PRICE_PER_NIGHT_TAG", "CREATED_AT AS LISTING_CREATED_AT"],
            "alias" : "SILVER_listings",
            "join_condition" : "SILVER_bookings.LISTING_ID = SILVER_listings.LISTING_ID"
        },
        {
            "table" : "AIRBNB.SILVER.SILVER_HOSTS",
            "columns" : ["HOST_ID", "HOST_NAME", "HOST_SINCE", "IS_SUPERHOST", "RESPONSE_RATE", "RESPONSE_RATE_QUALITY", "CREATED_AT AS HOST_CREATED_AT"],
            "alias" : "SILVER_hosts",
            "join_condition" : "SILVER_listings.HOST_ID = SILVER_hosts.HOST_ID"
        }
    ]
%}

SELECT
    {% for config in configs %}
        {% for col in config['columns'] %}
            {{ config.alias }}.{{ col }}
            {% if not loop.last %},{% endif %}
        {% endfor %}

        {% if not loop.last %},{% endif %}
    {% endfor %}
FROM
    {{ configs[0].table }} AS {{ configs[0].alias }}
    {% for config in configs[1:] %}
        LEFT JOIN {{ config.table }} AS {{ config.alias }}
        ON {{ config.join_condition }}
    {% endfor %}