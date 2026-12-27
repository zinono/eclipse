CREATE TABLE joueurs (
  id TEXT PRIMARY KEY, pseudo TEXT NOT NULL, cle TEXT NOT NULL UNIQUE,
  sel TEXT, passe TEXT, sel_secours TEXT, secours TEXT,
  bio TEXT NOT NULL DEFAULT '', titre TEXT NOT NULL DEFAULT '', c1 TEXT NOT NULL DEFAULT 'ff7a3d', c2 TEXT NOT NULL DEFAULT '5fe6d2', embleme INTEGER NOT NULL DEFAULT 0,
  xp INTEGER NOT NULL DEFAULT 0, points REAL NOT NULL DEFAULT 0, parties INTEGER NOT NULL DEFAULT 0, succes TEXT NOT NULL DEFAULT '[]',
  admin INTEGER NOT NULL DEFAULT 0, banni INTEGER NOT NULL DEFAULT 0, cree INTEGER NOT NULL, vu INTEGER NOT NULL);
CREATE INDEX joueurs_points ON joueurs(points DESC);
CREATE TABLE liens (fournisseur TEXT NOT NULL, externe TEXT NOT NULL, joueur TEXT NOT NULL, PRIMARY KEY (fournisseur, externe));
CREATE INDEX liens_joueur ON liens(joueur);
CREATE TABLE sessions (jeton TEXT PRIMARY KEY, joueur TEXT NOT NULL, fin INTEGER NOT NULL);
CREATE INDEX sessions_joueur ON sessions(joueur);
CREATE TABLE flux (id TEXT PRIMARY KEY, fournisseur TEXT NOT NULL, defi TEXT NOT NULL, code TEXT NOT NULL, etat TEXT NOT NULL, externe TEXT, joueur TEXT, pour TEXT, fin INTEGER NOT NULL);
CREATE TABLE freins (cle TEXT PRIMARY KEY, n INTEGER NOT NULL, fin INTEGER NOT NULL);
CREATE TABLE maps (
  id TEXT PRIMARY KEY, auteur TEXT NOT NULL, titre TEXT NOT NULL, artiste TEXT NOT NULL, texte TEXT NOT NULL, cherche TEXT NOT NULL,
  bpm REAL NOT NULL, duree REAL NOT NULL, c1 TEXT NOT NULL, c2 TEXT NOT NULL, diffs TEXT NOT NULL, etoiles REAL NOT NULL,
  rev INTEGER NOT NULL, taille INTEGER NOT NULL, sha TEXT NOT NULL, fichier TEXT NOT NULL DEFAULT '',
  aimes INTEGER NOT NULL DEFAULT 0, recus INTEGER NOT NULL DEFAULT 0, jouees INTEGER NOT NULL DEFAULT 0, coms INTEGER NOT NULL DEFAULT 0,
  etat TEXT NOT NULL DEFAULT 'attente', choix INTEGER NOT NULL DEFAULT 0, cree INTEGER NOT NULL, maj INTEGER NOT NULL);
CREATE INDEX maps_maj ON maps(etat, maj DESC);
CREATE INDEX maps_aimes ON maps(etat, aimes DESC);
CREATE INDEX maps_recus ON maps(etat, recus DESC);
CREATE INDEX maps_auteur ON maps(auteur);
CREATE TABLE aimes (joueur TEXT NOT NULL, map TEXT NOT NULL, PRIMARY KEY (joueur, map));
CREATE INDEX aimes_map ON aimes(map);
CREATE TABLE coms (id INTEGER PRIMARY KEY AUTOINCREMENT, map TEXT NOT NULL, joueur TEXT NOT NULL, texte TEXT NOT NULL, cree INTEGER NOT NULL, cache INTEGER NOT NULL DEFAULT 0);
CREATE INDEX coms_map ON coms(map, id DESC);
CREATE TABLE alertes (joueur TEXT NOT NULL, genre TEXT NOT NULL, cible TEXT NOT NULL, raison TEXT NOT NULL, cree INTEGER NOT NULL, PRIMARY KEY (joueur, genre, cible));
CREATE INDEX alertes_cible ON alertes(genre, cible);
CREATE TABLE scores (
  joueur TEXT NOT NULL, carte TEXT NOT NULL, score INTEGER NOT NULL, precis REAL NOT NULL, combo INTEGER NOT NULL, rang TEXT NOT NULL, mods TEXT NOT NULL,
  comptes TEXT NOT NULL, plein INTEGER NOT NULL, points REAL NOT NULL, rejeu INTEGER NOT NULL DEFAULT 0, cree INTEGER NOT NULL, PRIMARY KEY (joueur, carte));
CREATE INDEX scores_carte ON scores(carte, score DESC);
CREATE INDEX scores_points ON scores(joueur, points DESC);
CREATE TABLE rejeux (joueur TEXT NOT NULL, carte TEXT NOT NULL, donnees TEXT NOT NULL, PRIMARY KEY (joueur, carte));
CREATE TABLE defis (jour INTEGER NOT NULL, joueur TEXT NOT NULL, score INTEGER NOT NULL, precis REAL NOT NULL, cree INTEGER NOT NULL, PRIMARY KEY (jour, joueur));
CREATE INDEX defis_score ON defis(jour, score DESC);
CREATE TABLE amis (joueur TEXT NOT NULL, ami TEXT NOT NULL, PRIMARY KEY (joueur, ami));
