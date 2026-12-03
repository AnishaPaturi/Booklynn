ALTER TABLE book_reviews
    ADD COLUMN spice integer CHECK (spice BETWEEN 0 AND 5),
    ADD COLUMN fluff integer CHECK (fluff BETWEEN 0 AND 5),
    ADD COLUMN tear integer CHECK (tear BETWEEN 0 AND 5),
    ADD COLUMN humor integer CHECK (humor BETWEEN 0 AND 5),
    ADD COLUMN read_again boolean;
