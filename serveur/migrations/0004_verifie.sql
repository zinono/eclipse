-- Jugement ÉCLAT, score précédent (pour savoir qui vient de passer devant), origine d'une map, date de la dernière lecture des nouvelles.
ALTER TABLE scores ADD COLUMN eclats INTEGER NOT NULL DEFAULT 0;
ALTER TABLE scores ADD COLUMN avant INTEGER NOT NULL DEFAULT 0;
ALTER TABLE maps ADD COLUMN dapres TEXT NOT NULL DEFAULT '';
ALTER TABLE joueurs ADD COLUMN lu INTEGER NOT NULL DEFAULT 0;
UPDATE joueurs SET lu = CAST(strftime('%s', 'now') AS INTEGER);
UPDATE scores SET avant = score;
-- Scores faits sur une version remplacée : gardés à part, hors classement.
CREATE TABLE anciens (joueur TEXT NOT NULL, carte TEXT NOT NULL, rev INTEGER NOT NULL, score INTEGER NOT NULL, precis REAL NOT NULL, combo INTEGER NOT NULL, rang TEXT NOT NULL, mods TEXT NOT NULL, points REAL NOT NULL, cree INTEGER NOT NULL, PRIMARY KEY (joueur, carte, rev));
