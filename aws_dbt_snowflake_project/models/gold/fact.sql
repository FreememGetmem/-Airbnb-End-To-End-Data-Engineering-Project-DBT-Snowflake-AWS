{%
    set configs = [
        {
            "table" : "AIRBNB.GOLD.OBT",
            "columns" : ["BOOKING_ID", "HOST_ID","LISTING_ID","TOTAL_BOOKING_AMOUNT", "SERVICE_FEE", "CLEANING_FEE", "ACCOMMODATES", "BATHROOMS", "PRICE_PER_NIGHT", "RESPONSE_RATE"],
            "alias" : "GOLD_obt"
        },
        {
            "table" : "AIRBNB.GOLD.DIM_LISTINGS",
            "columns" : [],
            "alias" : "DIM_listings",
            "join_condition" : "GOLD_obt.LISTING_ID = DIM_listings.LISTING_ID"
        },
        {
            "table" : "AIRBNB.GOLD.DIM_HOSTS",
            "columns" : [],
            "alias" : "DIM_hosts",
            "join_condition" : "GOLD_obt.HOST_ID = DIM_hosts.HOST_ID"
        }
    ]
%}

SELECT
    {% for config in configs %}
        {% if config['columns'] %}
            {% for col in config['columns'] %}
                {{ config.alias }}.{{ col }}
                {% if not loop.last %},{% endif %}
            {% endfor %}
        {% endif %}

    {% endfor %}
FROM
    {{ configs[0].table }} AS {{ configs[0].alias }}
    {% for config in configs[1:] %}
        LEFT JOIN {{ config.table }} AS {{ config.alias }}
        ON {{ config.join_condition }}
    {% endfor %}