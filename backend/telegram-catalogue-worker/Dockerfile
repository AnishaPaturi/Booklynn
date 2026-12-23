FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY main.py catalogue_sync.py metadata.py .
RUN python -m py_compile catalogue_sync.py metadata.py
CMD ["python", "catalogue_sync.py"]
