FROM ollama/ollama

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENV QWEN_MODEL="qwen3:32b"

ENTRYPOINT ["/entrypoint.sh"]
