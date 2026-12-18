-- ============================================================================
-- Intercambio de cartas al final de una partida 1 vs 1 (API-20, RF-13, CU-07)
-- ============================================================================
-- El ganador se queda con una carta del rival que tiene en su Trophy Stack y,
-- si tiene cartas propias en el Trophy Stack del rival, le entrega una. El
-- intercambio se registra una sola vez por partida (intercambio.partida_id es
-- único): si se repite con los mismos datos, devuelve el registrado.
--
-- Devuelve el id del intercambio, si ya existía y los mazos que quedaron con
-- más copias de las que el dueño tiene (para avisarle que debe completarlos).
-- Errores (SQLSTATE P0001, el mensaje es el código):
--   SAME_PLAYER, STUDENT_NOT_FOUND, STUDENT_INACTIVE, CARD_NOT_OWNED,
--   TRADE_CONFLICT (la partida ya tiene otro intercambio registrado).

CREATE OR REPLACE FUNCTION public.registrar_intercambio(
  p_partida_id uuid,
  p_ganador_id uuid,
  p_perdedor_id uuid,
  p_carta_ganada_id text,
  p_carta_entregada_id text DEFAULT NULL
)
RETURNS TABLE (
  intercambio_id uuid,
  ya_registrado boolean,
  mazos_incompletos jsonb
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_existente public.intercambio%ROWTYPE;
  v_id uuid;
  v_activos int;
  v_cantidad int;
  v_incompletos jsonb;
BEGIN
  IF p_ganador_id = p_perdedor_id THEN
    RAISE EXCEPTION 'SAME_PLAYER';
  END IF;

  SELECT * INTO v_existente FROM public.intercambio i
  WHERE i.partida_id = p_partida_id;
  IF FOUND THEN
    IF v_existente.ganador_id = p_ganador_id
       AND v_existente.perdedor_id = p_perdedor_id
       AND v_existente.carta_ganada_id = p_carta_ganada_id
       AND v_existente.carta_entregada_id IS NOT DISTINCT FROM p_carta_entregada_id THEN
      RETURN QUERY SELECT v_existente.id, true, '[]'::jsonb;
      RETURN;
    END IF;
    RAISE EXCEPTION 'TRADE_CONFLICT';
  END IF;

  -- Bloquea a los dos estudiantes en orden fijo para evitar interbloqueos.
  PERFORM 1 FROM public.estudiante e
  WHERE e.id IN (p_ganador_id, p_perdedor_id)
  ORDER BY e.id
  FOR UPDATE;

  SELECT count(*) INTO v_activos FROM public.estudiante e
  WHERE e.id IN (p_ganador_id, p_perdedor_id);
  IF v_activos < 2 THEN
    RAISE EXCEPTION 'STUDENT_NOT_FOUND';
  END IF;
  SELECT count(*) INTO v_activos FROM public.estudiante e
  WHERE e.id IN (p_ganador_id, p_perdedor_id) AND e.activo;
  IF v_activos < 2 THEN
    RAISE EXCEPTION 'STUDENT_INACTIVE';
  END IF;

  -- Revisa en otra transacción concurrente que la partida siga libre.
  SELECT * INTO v_existente FROM public.intercambio i
  WHERE i.partida_id = p_partida_id;
  IF FOUND THEN
    RAISE EXCEPTION 'TRADE_CONFLICT';
  END IF;

  -- El perdedor entrega la carta ganada.
  SELECT c.cantidad INTO v_cantidad FROM public.coleccion c
  WHERE c.estudiante_id = p_perdedor_id AND c.carta_id = p_carta_ganada_id;
  IF coalesce(v_cantidad, 0) < 1 THEN
    RAISE EXCEPTION 'CARD_NOT_OWNED';
  END IF;

  -- El ganador entrega la suya, si corresponde.
  IF p_carta_entregada_id IS NOT NULL THEN
    SELECT c.cantidad INTO v_cantidad FROM public.coleccion c
    WHERE c.estudiante_id = p_ganador_id AND c.carta_id = p_carta_entregada_id;
    IF coalesce(v_cantidad, 0) < 1 THEN
      RAISE EXCEPTION 'CARD_NOT_OWNED';
    END IF;
  END IF;

  INSERT INTO public.intercambio (
    partida_id, ganador_id, perdedor_id, carta_ganada_id, carta_entregada_id
  )
  VALUES (
    p_partida_id, p_ganador_id, p_perdedor_id, p_carta_ganada_id,
    p_carta_entregada_id
  )
  RETURNING id INTO v_id;

  PERFORM public._mover_carta(p_perdedor_id, p_ganador_id, p_carta_ganada_id, v_id);
  IF p_carta_entregada_id IS NOT NULL THEN
    PERFORM public._mover_carta(p_ganador_id, p_perdedor_id, p_carta_entregada_id, v_id);
  END IF;

  -- Mazos que usan más copias de las que su dueño tiene ahora (RF-13, CU-07 5a).
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'mazo_id', m.id,
           'estudiante_id', m.estudiante_id,
           'carta_id', mc.carta_id
         )), '[]'::jsonb)
  INTO v_incompletos
  FROM public.mazo m
  JOIN public.mazo_carta mc ON mc.mazo_id = m.id
  LEFT JOIN public.coleccion c
    ON c.estudiante_id = m.estudiante_id AND c.carta_id = mc.carta_id
  WHERE m.estudiante_id IN (p_ganador_id, p_perdedor_id)
    AND mc.carta_id IN (p_carta_ganada_id, coalesce(p_carta_entregada_id, ''))
    AND mc.cantidad > coalesce(c.cantidad, 0);

  RETURN QUERY SELECT v_id, false, v_incompletos;
END;
$$;

-- Mueve una copia de una carta de un estudiante a otro y registra la
-- obtención. Solo la usa registrar_intercambio.
CREATE OR REPLACE FUNCTION public._mover_carta(
  p_desde uuid,
  p_hacia uuid,
  p_carta_id text,
  p_intercambio_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- coleccion.cantidad debe ser mayor que 0: la última copia se borra.
  DELETE FROM public.coleccion c
  WHERE c.estudiante_id = p_desde AND c.carta_id = p_carta_id AND c.cantidad <= 1;
  UPDATE public.coleccion c SET cantidad = c.cantidad - 1
  WHERE c.estudiante_id = p_desde AND c.carta_id = p_carta_id;

  INSERT INTO public.coleccion AS c (estudiante_id, carta_id, cantidad)
  VALUES (p_hacia, p_carta_id, 1)
  ON CONFLICT ON CONSTRAINT coleccion_pkey
  DO UPDATE SET cantidad = c.cantidad + 1;

  INSERT INTO public.obtencion_carta (estudiante_id, carta_id, origen, referencia_id)
  VALUES (p_hacia, p_carta_id, 'intercambio', p_intercambio_id);
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_intercambio(uuid, uuid, uuid, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_intercambio(uuid, uuid, uuid, text, text)
  TO service_role;
REVOKE ALL ON FUNCTION public._mover_carta(uuid, uuid, text, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._mover_carta(uuid, uuid, text, uuid)
  TO service_role;
