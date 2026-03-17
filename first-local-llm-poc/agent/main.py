from fastapi import FastAPI
from langchain_openai import ChatOpenAI

app = FastAPI()

llm = ChatOpenAI(
    base_url="http://vllm:8000/v1",
    api_key="local",
    model="Qwen/Qwen3-Coder-32B"
)

@app.get("/chat")
def chat(q: str):
    return {"response": llm.invoke(q).content}