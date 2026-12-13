"""
Script: app.py
Description: This script serves as the entry point for a FastAPI application.
"""

from fastapi import FastAPI

app = FastAPI()

@app.get("/")
def health_check():
    """
    Health check endpoint.
    """
    return {"status": "ok"}
