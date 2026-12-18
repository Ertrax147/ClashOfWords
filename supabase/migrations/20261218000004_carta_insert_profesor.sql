-- ============================================================================
-- El profesor puede crear cartas desde su panel (API-07, RF-02, CU-14)
-- ============================================================================
-- El esquema inicial dejó lectura y edición de carta para el profesor, pero no
-- creación, así que el insert del panel lo rechazaba RLS. Los Initial Effects
-- no se crean desde el panel (tienen lógica fija en el motor): solo se editan.

CREATE POLICY "carta_insert_profesor" ON public.carta
  FOR INSERT TO authenticated
  WITH CHECK (public.es_profesor() AND tipo <> 'initial_effect');
