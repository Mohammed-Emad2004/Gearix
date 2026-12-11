
-- Optional legacy product sample script. Setup never executes this file.
-- Select the isolated database explicitly in your SQL client before execution.
IF DB_NAME() <> N'GearixCheckoutIntegrationTest'
    THROW 51000, 'Refusing to seed a database other than GearixCheckoutIntegrationTest.', 1;
GO

SET NOCOUNT ON;

-- Verify that all required categories exist
IF EXISTS (
    SELECT v.CategoryName
    FROM (VALUES
        (N'CPU'), (N'GPU'), (N'RAM'), (N'Motherboards'),
        (N'Storage'), (N'PSU'), (N'Cooling'), (N'Laptops')
    ) v(CategoryName)
    WHERE NOT EXISTS (
        SELECT 1
        FROM dbo.Categories c
        WHERE c.Name = v.CategoryName
    )
)
BEGIN
    THROW 50001, 'One or more required categories are missing.', 1;
END;

-- Insert synthetic hardware products
INSERT INTO dbo.Products
    (Name, Price, Description, StockQuantity, CategoryId)
SELECT
    v.ProductName,
    v.Price,
    v.Description,
    v.StockQuantity,
    c.Id
FROM (VALUES

    -- CPU: 8 products
    (N'CPU', N'AMD Ryzen 5 5600',
     4500.00, N'AMD Ryzen 5 5600 desktop processor, 6 cores, 12 threads, Zen 3 architecture, AM4 socket, suitable for gaming and everyday computing.',
     10),

    (N'CPU', N'AMD Ryzen 5 5600X',
     5200.00, N'AMD Ryzen 5 5600X processor, 6 cores, 12 threads, Zen 3 architecture, AM4 socket, high performance for gaming and productivity.',
     8),

    (N'CPU', N'AMD Ryzen 7 5800X',
     7500.00, N'AMD Ryzen 7 5800X desktop CPU, 8 cores, 16 threads, Zen 3 architecture, AM4 socket, designed for demanding gaming and multitasking.',
     5),

    (N'CPU', N'AMD Ryzen 7 7800X3D',
     16500.00, N'AMD Ryzen 7 7800X3D gaming processor, 8 cores, 16 threads, 3D V-Cache technology, AM5 socket, optimized for high gaming performance.',
     4),

    (N'CPU', N'Intel Core i5-12400F',
     5000.00, N'Intel Core i5-12400F desktop processor, 6 cores, 12 threads, LGA1700 socket, efficient CPU for budget gaming and general computing.',
     12),

    (N'CPU', N'Intel Core i5-13400F',
     7500.00, N'Intel Core i5-13400F processor, 10 cores including performance and efficient cores, 16 threads, LGA1700 socket, gaming and productivity.',
     7),

    (N'CPU', N'Intel Core i7-13700K',
     14500.00, N'Intel Core i7-13700K unlocked desktop CPU, 16 cores, 24 threads, LGA1700 socket, suitable for gaming, streaming and heavy workloads.',
     3),

    (N'CPU', N'AMD Ryzen 9 7950X',
     24000.00, N'AMD Ryzen 9 7950X high-end desktop processor, 16 cores, 32 threads, Zen 4 architecture, AM5 socket, designed for professional workloads.',
     2),

    -- GPU: 8 products
    (N'GPU', N'NVIDIA GeForce RTX 4060 8GB',
     18000.00, N'NVIDIA GeForce RTX 4060 graphics card with 8GB GDDR6 VRAM, Ada Lovelace architecture, DLSS 3 support, suitable for 1080p gaming.',
     6),

    (N'GPU', N'NVIDIA GeForce RTX 4060 Ti 8GB',
     22000.00, N'NVIDIA GeForce RTX 4060 Ti graphics card, 8GB GDDR6 memory, ray tracing and DLSS 3 support, designed for high quality gaming.',
     5),

    (N'GPU', N'NVIDIA GeForce RTX 4070 12GB',
     29000.00, N'NVIDIA GeForce RTX 4070 GPU with 12GB GDDR6X VRAM, Ada Lovelace architecture, ray tracing and DLSS 3, suitable for 1440p gaming.',
     4),

    (N'GPU', N'NVIDIA GeForce RTX 4070 SUPER 12GB',
     34000.00, N'NVIDIA GeForce RTX 4070 SUPER graphics card with 12GB GDDR6X memory, high performance gaming and content creation GPU.',
     3),

    (N'GPU', N'NVIDIA GeForce RTX 4080 SUPER 16GB',
     52000.00, N'NVIDIA GeForce RTX 4080 SUPER GPU with 16GB GDDR6X VRAM, advanced ray tracing and DLSS, designed for high-end gaming.',
     2),

    (N'GPU', N'AMD Radeon RX 7600 8GB',
     15000.00, N'AMD Radeon RX 7600 graphics card with 8GB GDDR6 memory, RDNA 3 architecture, designed for 1080p gaming.',
     7),

    (N'GPU', N'AMD Radeon RX 7700 XT 12GB',
     26000.00, N'AMD Radeon RX 7700 XT GPU with 12GB GDDR6 VRAM, RDNA 3 architecture, suitable for 1440p gaming and graphics workloads.',
     4),

    (N'GPU', N'AMD Radeon RX 7800 XT 16GB',
     31000.00, N'AMD Radeon RX 7800 XT graphics card, 16GB GDDR6 memory, RDNA 3 architecture, designed for high performance 1440p gaming.',
     3),

    -- RAM: 6 products
    (N'RAM', N'Corsair Vengeance LPX 8GB DDR4',
     900.00, N'Corsair Vengeance LPX 8GB DDR4 desktop memory module, low profile heat spreader, suitable for compatible DDR4 systems.',
     20),

    (N'RAM', N'Corsair Vengeance LPX 16GB DDR4',
     1800.00, N'Corsair Vengeance LPX 16GB DDR4 RAM module, reliable desktop memory for gaming and multitasking on DDR4 motherboards.',
     18),

    (N'RAM', N'Kingston Fury Beast 16GB DDR4',
     1900.00, N'Kingston Fury Beast 16GB DDR4 desktop RAM, performance memory with heat spreader, designed for compatible DDR4 platforms.',
     15),

    (N'RAM', N'Corsair Vengeance 32GB DDR5',
     4200.00, N'Corsair Vengeance 32GB DDR5 desktop memory kit, high bandwidth memory for modern DDR5 compatible systems.',
     10),

    (N'RAM', N'Kingston Fury Beast 32GB DDR5',
     4000.00, N'Kingston Fury Beast 32GB DDR5 RAM kit, high performance memory for gaming and productivity on supported DDR5 platforms.',
     8),

    (N'RAM', N'G.Skill Trident Z5 RGB 32GB DDR5',
     5500.00, N'G.Skill Trident Z5 RGB 32GB DDR5 memory kit, premium desktop RAM with RGB lighting and performance heat spreaders.',
     6),

    -- Motherboards: 7 products
    (N'Motherboards', N'MSI B550M PRO-VDH WIFI',
     5500.00, N'MSI B550M PRO-VDH WIFI motherboard, AMD B550 chipset, AM4 socket, DDR4 memory support, compact micro ATX form factor.',
     7),

    (N'Motherboards', N'ASUS PRIME B550M-A',
     4800.00, N'ASUS PRIME B550M-A motherboard, AMD B550 chipset, AM4 socket, DDR4 support, micro ATX design for desktop systems.',
     6),

    (N'Motherboards', N'Gigabyte B550 AORUS ELITE V2',
     6800.00, N'Gigabyte B550 AORUS ELITE V2 motherboard, AMD B550 chipset, AM4 socket, DDR4 memory support and ATX form factor.',
     5),

    (N'Motherboards', N'MSI PRO B760M-A WIFI',
     7200.00, N'MSI PRO B760M-A WIFI motherboard, Intel B760 chipset, LGA1700 socket, DDR5 memory version, micro ATX form factor.',
     5),

    (N'Motherboards', N'ASUS TUF GAMING B760-PLUS WIFI',
     10500.00, N'ASUS TUF GAMING B760-PLUS WIFI motherboard, Intel B760 chipset, LGA1700 socket, DDR5 support and ATX form factor.',
     4),

    (N'Motherboards', N'MSI MAG B650 TOMAHAWK WIFI',
     12000.00, N'MSI MAG B650 TOMAHAWK WIFI motherboard, AMD B650 chipset, AM5 socket, DDR5 memory support and ATX form factor.',
     3),

    (N'Motherboards', N'ASUS ROG STRIX X670E-E GAMING WIFI',
     22000.00, N'ASUS ROG STRIX X670E-E GAMING WIFI motherboard, AMD X670E chipset, AM5 socket, DDR5 support and premium connectivity.',
     2),

    -- Storage: 7 products
    (N'Storage', N'Samsung 980 500GB NVMe SSD',
     2200.00, N'Samsung 980 500GB NVMe M.2 solid state drive, PCIe 3.0 interface, fast storage for operating systems and applications.',
     15),

    (N'Storage', N'Samsung 980 1TB NVMe SSD',
     4200.00, N'Samsung 980 1TB NVMe M.2 SSD, PCIe 3.0 storage, suitable for games, applications and fast desktop storage.',
     12),

    (N'Storage', N'Samsung 990 PRO 1TB NVMe SSD',
     6500.00, N'Samsung 990 PRO 1TB NVMe M.2 SSD, PCIe 4.0 interface, high speed storage for gaming and professional workloads.',
     8),

    (N'Storage', N'WD Blue SN580 1TB NVMe SSD',
     3900.00, N'Western Digital WD Blue SN580 1TB NVMe M.2 SSD, PCIe 4.0 storage for everyday computing and gaming.',
     10),

    (N'Storage', N'Kingston NV2 1TB NVMe SSD',
     3500.00, N'Kingston NV2 1TB NVMe M.2 solid state drive, PCIe 4.0 interface, compact storage for compatible desktop and laptop systems.',
     14),

    (N'Storage', N'Seagate Barracuda 2TB HDD',
     2800.00, N'Seagate Barracuda 2TB internal hard disk drive, SATA interface, large capacity storage for files, media and backups.',
     9),

    (N'Storage', N'Crucial MX500 1TB SATA SSD',
     4500.00, N'Crucial MX500 1TB 2.5 inch SATA solid state drive, reliable storage upgrade for compatible desktops and laptops.',
     7),

    -- PSU: 5 products
    (N'PSU', N'Corsair CV550 550W',
     2500.00, N'Corsair CV550 550W power supply unit, 80 PLUS Bronze efficiency, designed for compatible desktop PC builds.',
     10),

    (N'PSU', N'Cooler Master MWE 650 Bronze V2',
     3200.00, N'Cooler Master MWE 650 Bronze V2 650W power supply, 80 PLUS Bronze efficiency, suitable for gaming desktop systems.',
     8),

    (N'PSU', N'Corsair RM750e 750W',
     6500.00, N'Corsair RM750e 750W fully modular power supply, 80 PLUS Gold efficiency, designed for modern performance PC builds.',
     5),

    (N'PSU', N'XPG Core Reactor 850W',
     7800.00, N'XPG Core Reactor 850W power supply unit, 80 PLUS Gold efficiency, modular cables for high performance desktop systems.',
     4),

    (N'PSU', N'Corsair RM1000x 1000W',
     10500.00, N'Corsair RM1000x 1000W power supply, 80 PLUS Gold efficiency, fully modular design for demanding desktop PC builds.',
     3),

    -- Cooling: 5 products
    (N'Cooling', N'DeepCool AG400',
     1200.00, N'DeepCool AG400 tower air CPU cooler, single tower heatsink and fan design for compatible desktop processors.',
     12),

    (N'Cooling', N'Thermalright Peerless Assassin 120 SE',
     2200.00, N'Thermalright Peerless Assassin 120 SE dual tower air CPU cooler, designed for effective cooling in compatible desktop systems.',
     8),

    (N'Cooling', N'Noctua NH-D15',
     6500.00, N'Noctua NH-D15 premium dual tower air CPU cooler, high performance cooling solution with dual fan design.',
     3),

    (N'Cooling', N'Cooler Master ML240L V2 RGB',
     4200.00, N'Cooler Master ML240L V2 RGB liquid CPU cooler, 240mm radiator and RGB fans for compatible PC cases and processors.',
     5),

    (N'Cooling', N'Corsair iCUE H150i ELITE CAPELLIX XT',
     11500.00, N'Corsair iCUE H150i ELITE CAPELLIX XT liquid CPU cooler, 360mm radiator, RGB lighting and performance cooling.',
     2),

    -- Laptops: 4 products
    (N'Laptops', N'Lenovo IdeaPad Gaming 3',
     28000.00, N'Lenovo IdeaPad Gaming 3 laptop, gaming oriented notebook with dedicated graphics, designed for everyday use and gaming.',
     4),

    (N'Laptops', N'ASUS TUF Gaming F15',
     42000.00, N'ASUS TUF Gaming F15 laptop, gaming notebook with dedicated NVIDIA graphics, high refresh rate display and performance cooling.',
     3),

    (N'Laptops', N'HP Victus 15',
     35000.00, N'HP Victus 15 gaming laptop, dedicated graphics and performance hardware for gaming, study and productivity.',
     5),

    (N'Laptops', N'Dell G15 Gaming Laptop',
     45000.00, N'Dell G15 gaming laptop, performance notebook with dedicated graphics, designed for gaming and demanding computing tasks.',
     2)

) AS v(CategoryName, ProductName, Price, Description, StockQuantity)
INNER JOIN dbo.Categories c
    ON c.Name = v.CategoryName
WHERE NOT EXISTS (
    SELECT 1
    FROM dbo.Products p
    WHERE p.Name = v.ProductName
      AND p.CategoryId = c.Id
);

-- Verify inserted products
SELECT
    c.Name AS Category,
    COUNT(p.Id) AS ProductCount
FROM dbo.Categories c
LEFT JOIN dbo.Products p
    ON p.CategoryId = c.Id
GROUP BY c.Name
ORDER BY c.Name;

-- Total products
SELECT
    COUNT(*) AS TotalProducts
FROM dbo.Products;
GO
