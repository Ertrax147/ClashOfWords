-- ============================================================================
-- Clash of Words - Entrega transaccional del mazo inicial (API-11, RF-11)
-- Suma las cartas a la colección, registra su obtención con origen
-- 'mazo_inicial', crea el mazo si se pide y marca la entrega, todo junto.
-- Solo entrega una vez: si ya estaba entregado, devuelve false sin cambiar nada.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.entregar_mazo_inicial(
  p_estudiante_id uuid,
  p_initial_effect_id text,
  p_cartas jsonb,
  p_mazo_id uuid DEFAULT NULL,
  p_nombre text DEFAULT 'Starter deck'
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_entregado boolean;
BEGIN
  SELECT e.mazo_inicial_entregado
  INTO v_entregado
  FROM public.estudiante e
  WHERE e.id = p_estudiante_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'STUDENT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_entregado THEN
    RETURN false;
  END IF;

  -- Colección: las cartas del mazo más el Initial Effect
  INSERT INTO public.coleccion AS c (estudiante_id, carta_id, cantidad)
  SELECT p_estudiante_id, x.carta_id, sum(x.cantidad)::int
  FROM (
    SELECT r.carta_id, r.cantidad
    FROM jsonb_to_recordset(p_cartas) AS r(carta_id text, cantidad int)
    UNION ALL
    SELECT p_initial_effect_id, 1
  ) x
  GROUP BY x.carta_id
  ON CONFLICT ON CONSTRAINT coleccion_pkey
  DO UPDATE SET cantidad = c.cantidad + EXCLUDED.cantidad;

  -- Historial de cartas obtenidas: una fila por copia
  INSERT INTO public.obtencion_carta (estudiante_id, carta_id, origen, referencia_id)
  SELECT p_estudiante_id, r.carta_id, 'mazo_inicial', p_mazo_id
  FROM jsonb_to_recordset(p_cartas) AS r(carta_id text, cantidad int),
       generate_series(1, r.cantidad);

  INSERT INTO public.obtencion_carta (estudiante_id, carta_id, origen, referencia_id)
  VALUES (p_estudiante_id, p_initial_effect_id, 'mazo_inicial', p_mazo_id);

  -- Mazo activo, solo si la tablet mandó su id
  IF p_mazo_id IS NOT NULL THEN
    UPDATE public.mazo SET activo = false WHERE estudiante_id = p_estudiante_id;

    INSERT INTO public.mazo (id, estudiante_id, nombre, initial_effect_id, activo, actualizado_en)
    VALUES (p_mazo_id, p_estudiante_id, coalesce(nullif(trim(p_nombre), ''), 'Starter deck'),
            p_initial_effect_id, true, now())
    ON CONFLICT ON CONSTRAINT mazo_pkey DO NOTHING;

    INSERT INTO public.mazo_carta (mazo_id, carta_id, cantidad)
    SELECT p_mazo_id, r.carta_id, r.cantidad
    FROM jsonb_to_recordset(p_cartas) AS r(carta_id text, cantidad int)
    ON CONFLICT ON CONSTRAINT mazo_carta_pkey DO NOTHING;
  END IF;

  UPDATE public.estudiante
  SET mazo_inicial_entregado = true
  WHERE id = p_estudiante_id;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.entregar_mazo_inicial(uuid, text, jsonb, uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.entregar_mazo_inicial(uuid, text, jsonb, uuid, text)
  TO service_role;
