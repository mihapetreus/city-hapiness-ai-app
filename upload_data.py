import csv
import uuid
import os  # <-- ADD THIS LINE
from dotenv import load_dotenv  # <-- ADD THIS LINE
from azure.cosmos import CosmosClient


# --- 1. SETTINGS ---
# Load credentials from the .env file
load_dotenv()

# Get credentials from environment variables
COSMOS_DB_ENDPOINT = os.environ.get("COSMOS_DB_ENDPOINT")
COSMOS_DB_KEY = os.environ.get("COSMOS_DB_KEY")

# Make sure the variables were found
if not COSMOS_DB_ENDPOINT or not COSMOS_DB_KEY:
    raise ValueError("ERROR: Please set COSMOS_DB_ENDPOINT and COSMOS_DB_KEY in your .env file.")

# Keep these lines the same
DATABASE_NAME = "CityData"
CONTAINER_NAME = "Cities"
CSV_FILE_PATH = "city_happiness_index_2024.csv"

# --- 2. CONNECTION ---
# Connect to the Azure Cosmos DB account
try:
    client = CosmosClient(COSMOS_ENDPOINT, COSMOS_KEY)
    database = client.get_database_client(DATABASE_NAME)
    container = database.get_container_client(CONTAINER_NAME)
    print("Successfully connected to Cosmos DB.")
except Exception as e:
    print(f"Connection failed: {e}")
    exit() # Stop the script if connection fails

# --- 3. UPLOAD ---
# Open the CSV file and upload each row
print(f"Reading from {CSV_FILE_PATH}...")
# Use 'utf-8-sig' to handle hidden characters at the start of the file
with open(CSV_FILE_PATH, mode='r', encoding='utf-8-sig') as file:
    csv_reader = csv.DictReader(file)
    
    item_count = 0
    print("Starting data upload...")
    for row in csv_reader:
        # THE FIX: Add a unique 'id' to every single row before uploading
        row['id'] = str(uuid.uuid4())
        
        # This part just cleans up the numbers. It's not essential but is good practice.
        try:
            if 'Year' in row: row['Year'] = int(row['Year'])
            if 'Happiness_Score' in row: row['Happiness_Score'] = float(row['Happiness_Score'])
        except (ValueError, TypeError):
            pass # If a value can't be converted, just leave it as text

        # Upload the completed item to the database
        container.upsert_item(body=row)
        item_count += 1
        if item_count % 25 == 0:
            print(f"Uploaded {item_count} items...")

print(f"\nUpload complete! Total items uploaded: {item_count}")