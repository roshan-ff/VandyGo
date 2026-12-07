-- 0002 · Launch reference data (Pondicherry). Coordinates are approximate; verify on a map.
SET search_path = vg, extensions, public;

INSERT INTO cities (slug, name, state, center, default_radius_m, is_live) VALUES
  ('pondicherry', 'Pondicherry', 'Puducherry', ST_GeogFromText('POINT(79.8083 11.9416)'), 20000, true)
ON CONFLICT (slug) DO NOTHING;

INSERT INTO localities (city_id, slug, name, center)
SELECT c.id, v.slug, v.name, ST_GeogFromText(v.pt)
  FROM cities c,
       (VALUES ('white-town',     'White Town',     'POINT(79.8350 11.9340)'),
               ('heritage-town',  'Heritage Town',  'POINT(79.8290 11.9330)'),
               ('mission-street', 'Mission Street', 'POINT(79.8300 11.9370)'),
               ('bus-stand',      'New Bus Stand',  'POINT(79.8200 11.9370)'),
               ('lawspet',        'Lawspet',        'POINT(79.8180 11.9580)'),
               ('auroville',      'Auroville',      'POINT(79.8100 12.0070)'),
               ('villianur',      'Villianur',      'POINT(79.7600 11.9200)'),
               ('serenity-beach', 'Serenity Beach', 'POINT(79.8530 11.9870)')) AS v(slug, name, pt)
 WHERE c.slug = 'pondicherry'
ON CONFLICT (city_id, slug) DO NOTHING;

INSERT INTO vehicle_categories (slug, name, min_driver_age, required_licence_classes, sort_order) VALUES
  ('scooter',    'Scooter',          18, '{MCWOG,MCWG}', 1),
  ('ev_scooter', 'Electric scooter', 18, '{MCWOG,MCWG}', 2),
  ('bike',       'Motorbike',        18, '{MCWG}',       3),
  ('car',        'Car',              21, '{LMV}',        4)
ON CONFLICT (slug) DO NOTHING;
