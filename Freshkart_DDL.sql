create database Freshkart_db;
use Freshkart_db;

create TABLE customers (
	CustomerID 		INT PRIMARY KEY,
	CustomerName 	VARCHAR(100) not NULL ,
	City 			VARCHAR(50) not null,
	SignupDate 		DATE not NULL,
	PilotGroup 		VARCHAR(10),                   -- 'Targeted' / 'Generic' / NULL (not in pilot)
	Responded 		TINYINT default NULL,          -- 1 = redeemed pilot coupon within 30 days; NULL if not in pilot   
	CONSTRAINT chk_city CHECK (city IN ('Chennai', 'Coimbatore', 'Madurai')),
	CONSTRAINT chk_pilot CHECK (PilotGroup IN ('Targeted', 'Generic') OR PilotGroup is NULL)
	);

alter table customers drop constraint chk_pilot;

SELECT COUNT(*) AS total_rows_imported 
FROM products;
---------------

CREATE TABLE products (
    ProductID   VARCHAR(10) PRIMARY KEY,      
    ProductName VARCHAR(100) NOT NULL,
    Category    VARCHAR(50) NOT NULL,
    MRP         INT NOT NULL,
    CONSTRAINT chk_mrp CHECK (MRP > 0),
    CONSTRAINT chk_category CHECK (Category IN
        ('Staples','Dairy','Snacks','Beverages','Personal Care','Household','Fresh Produce'))
);
--------------

CREATE TABLE transactions (
    InvoiceNo   VARCHAR(20) NOT NULL,
    CustomerID  INT NOT NULL,
    ProductID   VARCHAR(10) NOT NULL,
    Quantity    INT NOT NULL,
    UnitPrice   DECIMAL(10,2) NOT NULL,
    StoreID     VARCHAR(10),
    InvoiceDate DATETIME NOT NULL,
    CONSTRAINT chk_quantity CHECK (Quantity <> 0),
    CONSTRAINT chk_unitprice CHECK (UnitPrice > 0),
    CONSTRAINT chk_invoice_not_cancelled CHECK (LEFT(InvoiceNo,1) <> 'C'),
    FOREIGN KEY (CustomerID) REFERENCES customers(CustomerID),
    FOREIGN KEY (ProductID)  REFERENCES products(ProductID)
);

ALTER TABLE transactions
  ADD COLUMN LineItemID INT AUTO_INCREMENT PRIMARY KEY FIRST;

DELETE FROM transactions
WHERE LineItemID IN (
    SELECT LineItemID FROM (
        SELECT LineItemID,
               ROW_NUMBER() OVER (
                   PARTITION BY InvoiceNo, InvoiceDate, CustomerID, ProductID, Quantity, UnitPrice, StoreID
                   ORDER BY LineItemID) AS rn
        FROM transactions
    ) numbered
    WHERE rn > 1
);
----------



