
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI(title="Employee CRUD API")

# Employee data model
class Employee(BaseModel):
    name: str
    department: str
    salary: float


# Temporary database
employees = {}


# Home endpoint
@app.get("/")
def home():
    return {"message": "Welcome to Employee API"}


# CREATE - Add employee
@app.post("/employees/{employee_id}", status_code=201)
def create_employee(employee_id: int, employee: Employee):

    if employee_id in employees:
        raise HTTPException(400, "Employee already exists")

    employees[employee_id] = employee

    return {
        "message": "Employee created successfully",
        "data": employee
    }


# READ - Get all employees
@app.get("/employees")
def get_employees():
    return employees


# READ - Get single employee
@app.get("/employees/{employee_id}")
def get_employee(employee_id: int):

    if employee_id not in employees:
        raise HTTPException(404, "Employee not found")

    return employees[employee_id]


# UPDATE - Update employee
@app.put("/employees/{employee_id}")
def update_employee(employee_id: int, employee: Employee):

    if employee_id not in employees:
        raise HTTPException(404, "Employee not found")

    employees[employee_id] = employee

    return {
        "message": "Employee updated successfully",
        "data": employee
    }


# DELETE - Delete employee
@app.delete("/employees/{employee_id}")
def delete_employee(employee_id: int):

    if employee_id not in employees:
        raise HTTPException(404, "Employee not found")

    del employees[employee_id]

    return {"message": "Employee deleted successfully"}
