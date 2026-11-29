-- R.A.I.L.D.A • marca exemplares que já tiveram etiqueta impressa (filtro "nunca impressas"). Execute uma vez no SQL Editor.
alter table acervo add column if not exists etiqueta_impressa boolean not null default false;
