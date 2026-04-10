
CREATE DATABASE IF NOT EXISTS splitease;
USE splitease;



CREATE TABLE users (
    user_id    INT AUTO_INCREMENT PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    email      VARCHAR(150) UNIQUE NOT NULL,
    phone      VARCHAR(15),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE groups_tbl (
    group_id   INT AUTO_INCREMENT PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    created_by INT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (created_by) REFERENCES users(user_id)
);

CREATE TABLE group_members (
    group_id  INT,
    user_id   INT,
    PRIMARY KEY (group_id, user_id),
    FOREIGN KEY (group_id) REFERENCES groups_tbl(group_id),
    FOREIGN KEY (user_id)  REFERENCES users(user_id)
);

CREATE TABLE expenses (
    expense_id   INT AUTO_INCREMENT PRIMARY KEY,
    group_id     INT NOT NULL,
    paid_by      INT NOT NULL,
    description  VARCHAR(255) NOT NULL,
    amount       DECIMAL(10,2) NOT NULL,
    expense_date DATE NOT NULL,
    FOREIGN KEY (group_id) REFERENCES groups_tbl(group_id),
    FOREIGN KEY (paid_by)  REFERENCES users(user_id)
);

CREATE TABLE expense_shares (
    share_id     INT AUTO_INCREMENT PRIMARY KEY,
    expense_id   INT NOT NULL,
    user_id      INT NOT NULL,
    share_amount DECIMAL(10,2) NOT NULL,
    is_settled   BOOLEAN DEFAULT FALSE,
    FOREIGN KEY (expense_id) REFERENCES expenses(expense_id),
    FOREIGN KEY (user_id)    REFERENCES users(user_id)
);

CREATE TABLE settlements (
    settlement_id INT AUTO_INCREMENT PRIMARY KEY,
    group_id      INT NOT NULL,
    paid_by       INT NOT NULL,
    paid_to       INT NOT NULL,
    amount        DECIMAL(10,2) NOT NULL,
    settled_at    DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (group_id) REFERENCES groups_tbl(group_id),
    FOREIGN KEY (paid_by)  REFERENCES users(user_id),
    FOREIGN KEY (paid_to)  REFERENCES users(user_id)
);



ALTER TABLE users ADD COLUMN upi_id VARCHAR(100);
ALTER TABLE expenses ADD COLUMN category VARCHAR(50) DEFAULT 'Other';



INSERT INTO users (name, email, phone) VALUES
('Aarav',  'aarav@mail.com',  '9800000001'),
('Rohan',  'rohan@mail.com',  '9800000002'),
('Priya',  'priya@mail.com',  '9800000003'),
('Sneha',  'sneha@mail.com',  '9800000004');

INSERT INTO groups_tbl (name, created_by) VALUES
('Goa Trip', 1),
('Flat 4B',  1);

INSERT INTO group_members VALUES
(1,1),(1,2),(1,3),(1,4),
(2,1),(2,2),(2,3);

INSERT INTO expenses (group_id, paid_by, description, amount, expense_date, category) VALUES
(1, 2, 'Hotel stay',      6400, '2025-04-07', 'Hotel'),
(1, 3, 'Cab to airport',   960, '2025-04-07', 'Travel'),
(1, 2, 'Water sports',    1600, '2025-04-08', 'Activity'),
(1, 1, 'Beach dinner',    2400, '2025-04-08', 'Food'),
(2, 1, 'Electricity bill',3600, '2025-04-01', 'Utilities');

-- equal split: 4 members → 1600 each for hotel
INSERT INTO expense_shares (expense_id, user_id, share_amount) VALUES
(1,1,1600),(1,2,1600),(1,3,1600),(1,4,1600),
(2,1,240), (2,2,240), (2,3,240), (2,4,240),
(3,1,400), (3,2,400), (3,3,400), (3,4,400),
(4,1,600), (4,2,600), (4,3,600), (4,4,600);



UPDATE expense_shares SET is_settled = TRUE WHERE expense_id = 4 AND user_id = 2;


UPDATE expenses SET description = 'Hotel stay (2 nights)' WHERE expense_id = 1;




DELETE FROM group_members WHERE user_id = 4 AND group_id = 2;




CREATE VIEW vw_balances AS
SELECT
    gm.group_id,
    u.name,
    COALESCE(SUM(CASE WHEN e.paid_by = u.user_id THEN e.amount ELSE 0 END), 0) AS total_paid,
    COALESCE(SUM(es.share_amount), 0)                                           AS total_share,
    COALESCE(SUM(CASE WHEN e.paid_by = u.user_id THEN e.amount ELSE 0 END), 0)
    - COALESCE(SUM(es.share_amount), 0)                                         AS net_balance
FROM group_members gm
JOIN users u          ON gm.user_id   = u.user_id
LEFT JOIN expenses e  ON e.group_id   = gm.group_id
LEFT JOIN expense_shares es ON es.expense_id = e.expense_id AND es.user_id = u.user_id
GROUP BY gm.group_id, u.user_id, u.name;


DELIMITER $$
CREATE TRIGGER trg_auto_settle
AFTER INSERT ON settlements
FOR EACH ROW
BEGIN
    UPDATE expense_shares es
    JOIN expenses e ON es.expense_id = e.expense_id
    SET es.is_settled = TRUE
    WHERE e.group_id = NEW.group_id
      AND es.user_id = NEW.paid_by
      AND e.paid_by  = NEW.paid_to;
END$$
DELIMITER ;


DELIMITER $$
CREATE PROCEDURE sp_add_expense(
    IN p_group_id    INT,
    IN p_paid_by     INT,
    IN p_desc        VARCHAR(255),
    IN p_amount      DECIMAL(10,2),
    IN p_date        DATE,
    IN p_category    VARCHAR(50)
)
BEGIN
    DECLARE v_id      INT;
    DECLARE v_members INT;
    DECLARE v_share   DECIMAL(10,2);

    SELECT COUNT(*) INTO v_members FROM group_members WHERE group_id = p_group_id;
    SET v_share = ROUND(p_amount / v_members, 2);

    INSERT INTO expenses (group_id, paid_by, description, amount, expense_date, category)
    VALUES (p_group_id, p_paid_by, p_desc, p_amount, p_date, p_category);

    SET v_id = LAST_INSERT_ID();

    INSERT INTO expense_shares (expense_id, user_id, share_amount)
    SELECT v_id, user_id, v_share FROM group_members WHERE group_id = p_group_id;
END$$
DELIMITER ;


SELECT e.description, e.amount, u.name AS paid_by, e.expense_date
FROM expenses e JOIN users u ON e.paid_by = u.user_id
WHERE e.group_id = 1;


SELECT u1.name AS owes, u2.name AS to_whom, es.share_amount
FROM expense_shares es
JOIN expenses e ON es.expense_id = e.expense_id
JOIN users u1   ON es.user_id    = u1.user_id
JOIN users u2   ON e.paid_by     = u2.user_id
WHERE es.is_settled = FALSE AND es.user_id <> e.paid_by;


SELECT category, SUM(amount) AS total
FROM expenses WHERE group_id = 1
GROUP BY category ORDER BY total DESC;


SELECT * FROM vw_balances WHERE group_id = 1;

CALL sp_add_expense(1, 1, 'Lunch', 1200.00, '2025-04-10', 'Food');
