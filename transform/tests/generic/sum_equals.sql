{#- Per ogni gruppo `group_by`, sum(column_name) deve essere uguale a `expected` (espressione aggregabile,
    es. any_value(total_change)) entro `tolerance`. Usato per: somma dei contributi = variazione totale. -#}
{% test sum_equals(model, column_name, expected, group_by, tolerance=0.000001) %}
select {{ group_by | join(', ') }},
       sum({{ column_name }}) as actual_sum,
       {{ expected }} as expected_value
from {{ model }}
group by {{ group_by | join(', ') }}
having abs(coalesce(sum({{ column_name }}), 0) - coalesce({{ expected }}, 0)) > {{ tolerance }}
{% endtest %}
