-- ============================================================================
-- Clash of Words - Esquema inicial en PostgreSQL (Supabase)
-- Incluye: 7 ENUMs, 14 tablas, restricciones CHECK/UNIQUE, triggers y RLS
-- ============================================================================

-- 1. Tipos ENUM (valores en inglés según el contrato v1.0)
CREATE TYPE public.tipo_carta AS ENUM ('creature', 'item', 'effect', 'initial_effect');
CREATE TYPE public.rareza_carta AS ENUM ('common', 'uncommon', 'rare', 'epic', 'legendary', 'value');
CREATE TYPE public.modalidad_partida AS ENUM ('contra_sistema', 'local_1v1');
CREATE TYPE public.dificultad_partida AS ENUM ('facil', 'normal');
CREATE TYPE public.resultado_partida AS ENUM ('victoria', 'derrota', 'empate');
CREATE TYPE public.tipo_recompensa AS ENUM ('coins', 'sobre');
CREATE TYPE public.origen_carta AS ENUM ('mazo_inicial', 'sobre', 'intercambio');

-- 2. Tablas base de usuarios y cursos
CREATE TABLE public.profesor (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  nombre_usuario text NOT NULL UNIQUE,
  pin_hash text,
  creado_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.curso (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  profesor_id uuid NOT NULL REFERENCES public.profesor(id) ON DELETE RESTRICT,
  nombre text NOT NULL CHECK (char_length(trim(nombre)) > 0),
  anio int NOT NULL CHECK (anio > 0),
  creado_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.estudiante (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  curso_id uuid NOT NULL REFERENCES public.curso(id) ON DELETE RESTRICT,
  nombre_usuario text NOT NULL UNIQUE,
  coins int NOT NULL DEFAULT 100 CHECK (coins >= 0),
  activo boolean NOT NULL DEFAULT true,
  mazo_inicial_entregado boolean NOT NULL DEFAULT false,
  creado_en timestamptz NOT NULL DEFAULT now()
);

-- 3. Catálogo de cartas y clases
CREATE TABLE public.clase (
  id serial PRIMARY KEY,
  nombre text NOT NULL UNIQUE CHECK (char_length(trim(nombre)) > 0)
);

CREATE TABLE public.carta (
  id text PRIMARY KEY,
  tipo public.tipo_carta NOT NULL,
  nombre text NOT NULL CHECK (char_length(trim(nombre)) > 0),
  rareza public.rareza_carta NOT NULL,
  power int CHECK (power IS NULL OR (power >= 0 AND power <= 9)),
  power_bonus int,
  duracion int CHECK (duracion IS NULL OR duracion > 0),
  duracion_infinita boolean NOT NULL DEFAULT false,
  rareza_otorgada public.rareza_carta,
  duracion_otorgada int CHECK (duracion_otorgada IS NULL OR duracion_otorgada > 0),
  duracion_otorgada_infinita boolean NOT NULL DEFAULT false,
  habilidades jsonb NOT NULL DEFAULT '[]'::jsonb,
  descripcion text,
  traduccion_habilidad text,
  imagen_url text NOT NULL,
  audio_url text,
  activa boolean NOT NULL DEFAULT true,
  actualizada_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.carta_clase (
  carta_id text NOT NULL REFERENCES public.carta(id) ON DELETE CASCADE,
  clase_id int NOT NULL REFERENCES public.clase(id) ON DELETE CASCADE,
  PRIMARY KEY (carta_id, clase_id)
);

-- 4. Colección y mazos de estudiantes
CREATE TABLE public.coleccion (
  estudiante_id uuid NOT NULL REFERENCES public.estudiante(id) ON DELETE CASCADE,
  carta_id text NOT NULL REFERENCES public.carta(id) ON DELETE RESTRICT,
  cantidad int NOT NULL CHECK (cantidad > 0),
  PRIMARY KEY (estudiante_id, carta_id)
);

CREATE TABLE public.mazo (
  id uuid PRIMARY KEY,
  estudiante_id uuid NOT NULL REFERENCES public.estudiante(id) ON DELETE CASCADE,
  nombre text NOT NULL CHECK (char_length(trim(nombre)) > 0),
  initial_effect_id text NOT NULL REFERENCES public.carta(id) ON DELETE RESTRICT,
  activo boolean NOT NULL DEFAULT false,
  actualizado_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.mazo_carta (
  mazo_id uuid NOT NULL REFERENCES public.mazo(id) ON DELETE CASCADE,
  carta_id text NOT NULL REFERENCES public.carta(id) ON DELETE RESTRICT,
  cantidad int NOT NULL CHECK (cantidad >= 1 AND cantidad <= 3),
  PRIMARY KEY (mazo_id, carta_id)
);

CREATE TABLE public.obtencion_carta (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  estudiante_id uuid NOT NULL REFERENCES public.estudiante(id) ON DELETE CASCADE,
  carta_id text NOT NULL REFERENCES public.carta(id) ON DELETE RESTRICT,
  origen public.origen_carta NOT NULL,
  referencia_id uuid,
  obtenida_en timestamptz NOT NULL DEFAULT now()
);

-- 5. Economía: códigos y canjes
CREATE TABLE public.codigo_canje (
  codigo text PRIMARY KEY,
  profesor_id uuid NOT NULL REFERENCES public.profesor(id) ON DELETE RESTRICT,
  tipo public.tipo_recompensa NOT NULL,
  cantidad_coins int CHECK (cantidad_coins IS NULL OR cantidad_coins > 0),
  max_canjes int NOT NULL CHECK (max_canjes > 0),
  creado_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.canje (
  codigo text NOT NULL REFERENCES public.codigo_canje(codigo) ON DELETE CASCADE,
  estudiante_id uuid NOT NULL REFERENCES public.estudiante(id) ON DELETE CASCADE,
  canjeado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (codigo, estudiante_id)
);

-- 6. Partidas e intercambios
CREATE TABLE public.registro_partida (
  id uuid PRIMARY KEY,
  partida_id uuid NOT NULL,
  estudiante_id uuid NOT NULL REFERENCES public.estudiante(id) ON DELETE CASCADE,
  modalidad public.modalidad_partida NOT NULL,
  dificultad public.dificultad_partida,
  rival_id uuid REFERENCES public.estudiante(id) ON DELETE SET NULL,
  resultado public.resultado_partida NOT NULL,
  trofeos int NOT NULL CHECK (trofeos >= 0),
  jugada_en timestamptz NOT NULL,
  recibido_en timestamptz NOT NULL DEFAULT now(),
  UNIQUE (partida_id, estudiante_id)
);

CREATE TABLE public.intercambio (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partida_id uuid NOT NULL UNIQUE,
  ganador_id uuid NOT NULL REFERENCES public.estudiante(id) ON DELETE RESTRICT,
  perdedor_id uuid NOT NULL REFERENCES public.estudiante(id) ON DELETE RESTRICT,
  carta_ganada_id text NOT NULL REFERENCES public.carta(id) ON DELETE RESTRICT,
  carta_entregada_id text REFERENCES public.carta(id) ON DELETE RESTRICT,
  realizado_en timestamptz NOT NULL DEFAULT now()
);

-- ============================================================================
-- 7. Triggers y funciones de ayuda
-- ============================================================================

-- Actualizar carta.actualizada_en automáticamente en cada edición
CREATE OR REPLACE FUNCTION public.actualizar_timestamp_carta()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.actualizada_en = now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_carta_actualizada_en
BEFORE UPDATE ON public.carta
FOR EACH ROW
EXECUTE FUNCTION public.actualizar_timestamp_carta();

-- Verificar si el usuario autenticado tiene rol profesor en app_metadata
CREATE OR REPLACE FUNCTION public.es_profesor()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    (auth.jwt() -> 'app_metadata' ->> 'role') = 'profesor',
    false
  );
$$;

-- Verificar si un curso pertenece al profesor autenticado
CREATE OR REPLACE FUNCTION public.es_curso_del_profesor(p_curso_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.curso c
    WHERE c.id = p_curso_id
      AND c.profesor_id = auth.uid()
  );
$$;

-- ============================================================================
-- 8. Row Level Security (RLS) en todas las tablas
-- ============================================================================

ALTER TABLE public.profesor ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.curso ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.estudiante ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clase ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.carta ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.carta_clase ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coleccion ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mazo ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mazo_carta ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.obtencion_carta ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.codigo_canje ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.canje ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.registro_partida ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.intercambio ENABLE ROW LEVEL SECURITY;

-- Profesor: solo lee su propio registro
CREATE POLICY "profesor_select_propio" ON public.profesor
  FOR SELECT TO authenticated
  USING (id = auth.uid() AND public.es_profesor());

-- Curso: el profesor gestiona sus propios cursos
CREATE POLICY "curso_select_propio" ON public.curso
  FOR SELECT TO authenticated
  USING (profesor_id = auth.uid() AND public.es_profesor());

CREATE POLICY "curso_insert_propio" ON public.curso
  FOR INSERT TO authenticated
  WITH CHECK (profesor_id = auth.uid() AND public.es_profesor());

CREATE POLICY "curso_update_propio" ON public.curso
  FOR UPDATE TO authenticated
  USING (profesor_id = auth.uid() AND public.es_profesor())
  WITH CHECK (profesor_id = auth.uid() AND public.es_profesor());

-- Estudiante: lee su propia fila; profesor lee y mueve estudiantes de sus cursos
CREATE POLICY "estudiante_select_propio" ON public.estudiante
  FOR SELECT TO authenticated
  USING (id = auth.uid());

CREATE POLICY "estudiante_select_profesor" ON public.estudiante
  FOR SELECT TO authenticated
  USING (public.es_profesor() AND public.es_curso_del_profesor(curso_id));

CREATE POLICY "estudiante_update_profesor" ON public.estudiante
  FOR UPDATE TO authenticated
  USING (public.es_profesor() AND public.es_curso_del_profesor(curso_id))
  WITH CHECK (public.es_profesor() AND public.es_curso_del_profesor(curso_id));

-- Catálogo (carta, clase, carta_clase): lectura para todo usuario autenticado; escritura para profesor
CREATE POLICY "clase_select_autenticado" ON public.clase
  FOR SELECT TO authenticated
  USING (true);

CREATE POLICY "clase_insert_profesor" ON public.clase
  FOR INSERT TO authenticated
  WITH CHECK (public.es_profesor());

CREATE POLICY "carta_select_autenticado" ON public.carta
  FOR SELECT TO authenticated
  USING (true);

CREATE POLICY "carta_update_profesor" ON public.carta
  FOR UPDATE TO authenticated
  USING (public.es_profesor())
  WITH CHECK (public.es_profesor());

CREATE POLICY "carta_clase_select_autenticado" ON public.carta_clase
  FOR SELECT TO authenticated
  USING (true);

CREATE POLICY "carta_clase_insert_profesor" ON public.carta_clase
  FOR INSERT TO authenticated
  WITH CHECK (public.es_profesor());

CREATE POLICY "carta_clase_delete_profesor" ON public.carta_clase
  FOR DELETE TO authenticated
  USING (public.es_profesor());

-- Colección: estudiante lee la suya; profesor lee la de sus alumnos (escritura solo vía Edge Functions)
CREATE POLICY "coleccion_select_propio" ON public.coleccion
  FOR SELECT TO authenticated
  USING (estudiante_id = auth.uid());

CREATE POLICY "coleccion_select_profesor" ON public.coleccion
  FOR SELECT TO authenticated
  USING (
    public.es_profesor() AND EXISTS (
      SELECT 1 FROM public.estudiante e
      WHERE e.id = coleccion.estudiante_id
        AND public.es_curso_del_profesor(e.curso_id)
    )
  );

-- Mazos y mazo_carta: estudiante lee los suyos (escritura vía Edge Function API-13)
CREATE POLICY "mazo_select_propio" ON public.mazo
  FOR SELECT TO authenticated
  USING (estudiante_id = auth.uid());

CREATE POLICY "mazo_carta_select_propio" ON public.mazo_carta
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.mazo m
      WHERE m.id = mazo_carta.mazo_id
        AND m.estudiante_id = auth.uid()
    )
  );

-- Obtención de cartas: estudiante lee su historial; profesor lee el de sus cursos
CREATE POLICY "obtencion_carta_select_propio" ON public.obtencion_carta
  FOR SELECT TO authenticated
  USING (estudiante_id = auth.uid());

CREATE POLICY "obtencion_carta_select_profesor" ON public.obtencion_carta
  FOR SELECT TO authenticated
  USING (
    public.es_profesor() AND EXISTS (
      SELECT 1 FROM public.estudiante e
      WHERE e.id = obtencion_carta.estudiante_id
        AND public.es_curso_del_profesor(e.curso_id)
    )
  );

-- Códigos de canje y canjes: profesor lee sus códigos y canjes asociados
CREATE POLICY "codigo_canje_select_profesor" ON public.codigo_canje
  FOR SELECT TO authenticated
  USING (profesor_id = auth.uid() AND public.es_profesor());

CREATE POLICY "canje_select_profesor" ON public.canje
  FOR SELECT TO authenticated
  USING (
    public.es_profesor() AND EXISTS (
      SELECT 1 FROM public.codigo_canje cc
      WHERE cc.codigo = canje.codigo
        AND cc.profesor_id = auth.uid()
    )
  );

-- Registro de partidas: estudiante lee las suyas; profesor lee las de sus cursos
CREATE POLICY "registro_partida_select_propio" ON public.registro_partida
  FOR SELECT TO authenticated
  USING (estudiante_id = auth.uid());

CREATE POLICY "registro_partida_select_profesor" ON public.registro_partida
  FOR SELECT TO authenticated
  USING (
    public.es_profesor() AND EXISTS (
      SELECT 1 FROM public.estudiante e
      WHERE e.id = registro_partida.estudiante_id
        AND public.es_curso_del_profesor(e.curso_id)
    )
  );

-- Intercambios: participantes leen los suyos
CREATE POLICY "intercambio_select_participante" ON public.intercambio
  FOR SELECT TO authenticated
  USING (ganador_id = auth.uid() OR perdedor_id = auth.uid());
